import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/post/widgets/post_card.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/widgets/feature_info_widgets.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/social/saves/providers/save_provider.dart';
import 'package:time_chart/widgets/logger.dart';

class UserPostFeedScreen extends StatefulWidget {
  final String userId;
  final int initialIndex;
  final String? initialPostId; // 👈 Added initialPostId
  final List<PostModel>? preloadedPosts;
  final String? title;
  final String? tabType; // 👈 Added tabType

  const UserPostFeedScreen({
    super.key,
    required this.userId,
    this.initialIndex = 0,
    this.initialPostId, // 👈 Added initialPostId
    this.preloadedPosts,
    this.title,
    this.tabType, // 👈 Added tabType
  });

  @override
  State<UserPostFeedScreen> createState() => _UserPostFeedScreenState();
}

class _UserPostFeedScreenState extends State<UserPostFeedScreen> {
  final ItemScrollController itemScrollController = ItemScrollController();
  final ItemPositionsListener itemPositionsListener =
      ItemPositionsListener.create();
  final Map<String, bool> _postViewRecorded = {};
  int _initialScrollIndex = 0;
  bool _hasScrolledToInitial = false;
  UserProfile? _userProfile;
  bool _isLoadingProfile = false;

  @override
  void initState() {
    super.initState();
    _fetchUserProfile();
    _resolveInitialIndex();
    itemPositionsListener.itemPositions.addListener(_onScroll);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.tabType != 'saved' && widget.tabType != 'single') {
        context.read<PostProvider>().loadUserPosts(widget.userId);
      }
    });
  }

  Future<void> _fetchUserProfile() async {
    if (_isLoadingProfile) return;
    setState(() => _isLoadingProfile = true);

    try {
      final profile = await context.read<ProfileProvider>().getProfileById(
        widget.userId,
      );
      if (mounted) {
        setState(() {
          _userProfile = profile;
          _isLoadingProfile = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingProfile = false);
    }
  }

  @override
  void dispose() {
    itemPositionsListener.itemPositions.removeListener(_onScroll);
    super.dispose();
  }

  void _resolveInitialIndex() {
    if (widget.preloadedPosts != null && widget.initialPostId != null) {
      _initialScrollIndex = widget.preloadedPosts!.indexWhere(
        (p) => p.id == widget.initialPostId,
      );
      if (_initialScrollIndex == -1) _initialScrollIndex = widget.initialIndex;
    } else {
      _initialScrollIndex = widget.initialIndex;
    }
    _initialScrollIndex = _initialScrollIndex.clamp(0, 999999);
  }

  void _onScroll() {
    if (!itemPositionsListener.itemPositions.value.isNotEmpty) return;

    final positions = itemPositionsListener.itemPositions.value;
    int maxIndex = 0;
    for (var position in positions) {
      if (position.index > maxIndex) {
        maxIndex = position.index;
      }
    }

    if (widget.tabType == 'saved') {
      final saveProvider = context.read<SaveProvider>();
      final currentListLength = saveProvider.savedPosts.posts.length;
      if (maxIndex >= currentListLength - 3 &&
          saveProvider.savedPosts.hasMore &&
          !saveProvider.isLoading) {
        saveProvider.loadMoreSavedPosts();
      }
    }
  }

  Future<void> _handleRefresh() async {
    if (widget.tabType != 'saved') {
      await context.read<PostProvider>().loadUserPosts(widget.userId);
    }
  }

  @override
  Widget build(BuildContext context) {
    logI(
      'UserPostFeedScreen build() - tabType: ${widget.tabType}, preloadedCount: ${widget.preloadedPosts?.length}, initialIndex: ${widget.initialIndex}, initialPostId: ${widget.initialPostId}',
    );
    final theme = Theme.of(context);
    final currentUserId = Supabase.instance.client.auth.currentUser?.id ?? '';

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: theme.scaffoldBackgroundColor,
          surfaceTintColor: Colors.transparent,
          foregroundColor: theme.colorScheme.onSurface,
          title: widget.tabType == 'saved'
              ? Text(
                  widget.title ?? 'Saved Posts',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                )
              : _isLoadingProfile
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: FuturisticLoadingIndicator(strokeWidth: 2),
                )
              : Builder(
                  builder: (context) {
                    final profile = _userProfile;
                    final profDisplay = profile?.displayName.trim();
                    final String displayName =
                        (profDisplay != null && profDisplay.isNotEmpty)
                        ? profDisplay
                        : ((widget.title != null &&
                                  widget.title!.trim().isNotEmpty)
                              ? widget.title!.trim()
                              : 'Posts');
                    final String? rawUsername = profile?.username.trim();
                    final bool isUsernameDistinct =
                        rawUsername != null &&
                        rawUsername.isNotEmpty &&
                        rawUsername.toLowerCase() !=
                            displayName.toLowerCase() &&
                        rawUsername != 'Unknown User';

                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        UserAvatarCached(
                          imageUrl: _userProfile?.profileUrl,
                          name: displayName,
                          size: 34,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                displayName,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: theme.colorScheme.onSurface,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (isUsernameDistinct)
                                Text(
                                  '@$rawUsername',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: theme.colorScheme.onSurface,
            ),
            onPressed: () => context.pop(),
          ),
          actions: [
            IconButton(
              icon: Icon(
                Icons.help_outline_rounded,
                size: 22,
                color: theme.colorScheme.onSurface,
              ),
              onPressed: () => FeatureInfoCard.showEliteDialog(
                context,
                EliteFeatures.postFeed,
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Consumer<PostProvider>(
          builder: (context, postProvider, child) {
            // 🛡️ DYNAMIC RESOLUTION: Sync with provider for the specific user
            final List<PostModel> providerPosts = postProvider.getUserPosts(
              widget.userId,
            );

            List<PostModel> posts = [];
            final bool isSavedTab = widget.tabType == 'saved';

            if (isSavedTab) {
              final saveProvider = context.watch<SaveProvider>();
              posts = saveProvider.savedPosts.posts
                  .map((p) => p.toPostModel())
                  .toList();
            } else {
              if (providerPosts.isNotEmpty) {
                posts = providerPosts;
              }
            }

            // Fallback to preloaded if empty
            if (posts.isEmpty &&
                widget.preloadedPosts != null &&
                widget.preloadedPosts!.isNotEmpty) {
              posts = widget.preloadedPosts!;
            }

            // Try to get profile info from first post if not loaded yet
            if (_userProfile == null && posts.isNotEmpty) {
              final firstPost = posts.first;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _userProfile == null) {
                  setState(() {
                    _userProfile = UserProfile(
                      id: widget.userId,
                      userId: widget.userId,
                      email: '', // Not needed for UI display
                      username: firstPost.username ?? '',
                      displayName: firstPost.displayName ?? '',
                      profileUrl: firstPost.profileUrl,
                      createdAt: firstPost.publishedAt,
                      updatedAt: DateTime.now(),
                    );
                  });
                }
              });
            }

            if (!_hasScrolledToInitial && posts.isNotEmpty) {
              if (widget.initialPostId != null) {
                final foundIndex = posts.indexWhere(
                  (p) => p.id == widget.initialPostId,
                );
                logI(
                  'UserPostFeedScreen: Resolved target post - initialPostId: ${widget.initialPostId}, foundIndex: $foundIndex, totalPosts: ${posts.length}',
                );
                if (foundIndex != -1) {
                  _initialScrollIndex = foundIndex;
                }
              }
              _hasScrolledToInitial = true;

              // Safe one-shot jump after the list is built
              Future.delayed(const Duration(milliseconds: 100), () {
                if (mounted && itemScrollController.isAttached) {
                  logI(
                    'UserPostFeedScreen: Jumping to index $_initialScrollIndex',
                  );
                  itemScrollController.jumpTo(index: _initialScrollIndex);
                } else if (mounted) {
                  logW(
                    'UserPostFeedScreen: itemScrollController NOT attached after 100ms',
                  );
                }
              });
            }

            if (posts.isEmpty && !postProvider.isLoadingUser) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.post_add_rounded,
                      size: 64,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No posts available.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            }

            if (posts.isEmpty && postProvider.isLoadingUser) {
              return const Center(child: FuturisticLoadingIndicator());
            }

            return RefreshIndicator(
              onRefresh: _handleRefresh,
              color: theme.colorScheme.primary,
              backgroundColor: theme.colorScheme.surface,
              child: ScrollablePositionedList.builder(
                itemCount: posts.length,
                initialScrollIndex: _initialScrollIndex,
                physics: const AlwaysScrollableScrollPhysics(),
                itemBuilder: (context, index) {
                  final postModel = posts[index];

                  // Record view when post becomes visible
                  if (!_postViewRecorded.containsKey(postModel.id)) {
                    _postViewRecorded[postModel.id] = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        context.read<PostViewProvider>().recordViewWithDebounce(
                          postId: postModel.id,
                          source: ViewSource.profile,
                        );
                      }
                    });
                  }

                  // Map to FeedPost to maintain compatibility with PostCard
                  // 🛡️ Enhanced Fallback: Use screen-level profile if post metadata is missing
                  final feedPost = FeedPost(
                    post: postModel,
                    username: postModel.isRepost
                        ? (postModel.repostedByUsername ??
                              _userProfile?.username ??
                              postModel.username)
                        : (postModel.username ?? _userProfile?.username),
                    displayName: postModel.isRepost
                        ? (postModel.repostedByDisplayName ??
                              _userProfile?.displayName ??
                              postModel.displayName)
                        : (postModel.displayName ?? _userProfile?.displayName),
                    profileUrl: postModel.isRepost
                        ? (postModel.repostedByProfileUrl ??
                              _userProfile?.profileUrl ??
                              postModel.profileUrl)
                        : (postModel.profileUrl ?? _userProfile?.profileUrl),
                  );

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: PostCard(
                      post: feedPost,
                      currentUserId: currentUserId,
                      isInDetailView: false,
                    ),
                  );
                },
                itemScrollController: itemScrollController,
                itemPositionsListener: itemPositionsListener,
              ),
            );
          },
        ),
      ),
    );
  }
}
