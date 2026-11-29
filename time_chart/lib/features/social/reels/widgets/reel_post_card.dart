import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flutter/services.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/social/post/widgets/helper/post_bottom_share_sheet.dart';
import 'package:time_chart/features/social/post/widgets/helper/post_bottom_menu_sheet.dart';
import 'package:time_chart/features/social/post/widgets/helper/post_source_helper.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:time_chart/features/social/post/widgets/helper/original_owner_watermark.dart';
import 'package:time_chart/features/social/post/widgets/helper/post_caption.dart';
import 'package:time_chart/features/social/comments/bottom_sheets/comments_bottom_sheet.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';

import '../../../../../media_utility/universal_media_service.dart';
import '../../../../../widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import '../../follow/providers/follow_provider.dart';
import '../../post/providers/post_provider.dart';
import '../../post/models/post_model.dart';
import '../../reactions/models/reactions_model.dart';
import '../../reactions/providers/reaction_provider.dart';
import '../../reactions/widgets/reaction_button.dart';
import '../../saves/widgets/save_sbutton.dart';

class ReelPostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onSharePressed;
  final VoidCallback? onMenuPressed;
  final VoidCallback? onNextReel;
  final VoidCallback? onPreviousReel;

  const ReelPostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.onCommentPressed,
    this.onSharePressed,
    this.onMenuPressed,
    this.onNextReel,
    this.onPreviousReel,
  });

  @override
  State<ReelPostCard> createState() => _ReelPostCardState();
}

class _ReelPostCardState extends State<ReelPostCard>
    with TickerProviderStateMixin {
  String? _validAvatarUrl;
  final UniversalMediaService _mediaService = UniversalMediaService();

  // Video player
  VideoPlayerController? _videoController;
  bool _isVideoInitialized = false;
  bool _isMuted = false;
  bool _isPaused = false;
  bool _hasVideoError = false;

  // Animation controllers
  late AnimationController _musicNoteController;
  late AnimationController _fallbackProgressController;
  late AnimationController _heartAnimController;

  // State
  bool _isFollowing = false;
  bool _showPlayPauseHint = false;
  bool _isCaptionExpanded = false;
  bool _showDoubleTapHeart = false;

  @override
  void initState() {
    super.initState();

    _heartAnimController = AnimationController(
      duration: const Duration(milliseconds: 700),
      vsync: this,
    );

    _musicNoteController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    _fallbackProgressController = AnimationController(
      duration: const Duration(seconds: 15), // 15 seconds for images/audio
      vsync: this,
    );
    _fallbackProgressController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onNextReel?.call();
      }
    });

    if (widget.post.profileUrl != null) {
      _loadReelAvatar();
    }

    _initializeVideo();
    _checkFollowStatus();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_musicNoteController.isAnimating) _musicNoteController.stop();
    } else if (!_musicNoteController.isAnimating) {
      _musicNoteController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ReelPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.post.post.id != oldWidget.post.post.id) {
      _videoController?.dispose();
      _videoController = null;
      _isVideoInitialized = false;
      _hasVideoError = false;
      _validAvatarUrl = null;
      if (widget.post.profileUrl != null) {
        _loadReelAvatar();
      }
      _initializeVideo();
      _checkFollowStatus();
    }
  }

  Future<void> _checkFollowStatus() async {
    if (widget.post.post.userId == widget.currentUserId) return;
    try {
      final isFollowing = await context.read<FollowProvider>().isFollowing(
        widget.post.post.userId,
      );
      if (mounted) {
        setState(() => _isFollowing = isFollowing);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _heartAnimController.dispose();
    _musicNoteController.dispose();
    _fallbackProgressController.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _loadReelAvatar() async {
    final validUrl = await _mediaService.getValidAvatarUrl(
      widget.post.profileUrl,
    );
    if (mounted) {
      setState(() => _validAvatarUrl = validUrl);
    }
  }

  Future<void> _initializeVideo() async {
    final media = widget.post.post.media;
    if (media.isEmpty) return;

    try {
      final videoMedia = media.firstWhere(
        (m) => m.type == 'video' || m.type == 'reel',
        orElse: () => media.first,
      );

      if (videoMedia.type != 'video' && videoMedia.type != 'reel') {
        // Not a video, don't try to initialize VideoPlayer
        return;
      }

      String effectiveUrl = videoMedia.url;

      // Use UniversalMediaService to resolve Supabase storage paths
      if (!effectiveUrl.startsWith('http') &&
          !effectiveUrl.startsWith('/') &&
          !effectiveUrl.startsWith('file://')) {
        final resolved = await _mediaService.resolveUrl(
          effectiveUrl,
          MediaBucket.socialMedia,
        );
        if (resolved != null) {
          effectiveUrl = resolved;
        }
      }

      // Handle local files vs network files
      if (effectiveUrl.startsWith('file://')) {
        effectiveUrl = Uri.parse(effectiveUrl).toFilePath();
      }

      VideoPlayerController controller;
      if (effectiveUrl.startsWith('/')) {
        final file = File(effectiveUrl);
        if (!file.existsSync()) {
          logW('Local video file not found: $effectiveUrl');
          return;
        }
        controller = VideoPlayerController.file(file);
      } else {
        controller = VideoPlayerController.networkUrl(Uri.parse(effectiveUrl));
      }

      await controller.initialize();
      controller.setLooping(false);

      if (mounted) {
        setState(() {
          _videoController = controller;
          _isVideoInitialized = true;
          _hasVideoError = false;
        });
        // Let VisibilityDetector handle play()
      } else {
        controller.dispose();
      }
    } catch (e) {
      logE('Error initializing reel video', error: e);
      if (mounted) {
        setState(() => _hasVideoError = true);
      }
    }
  }

  void _handleDoubleTap() {
    HapticFeedback.mediumImpact();
    setState(() => _showDoubleTapHeart = true);
    _heartAnimController.forward(from: 0.0).then((_) {
      if (mounted) setState(() => _showDoubleTapHeart = false);
    });

    // Like the reel if not already liked
    final reactionProvider = context.read<ReactionProvider>();
    final state = reactionProvider.getReactionState(
      ReactionTargetType.post,
      widget.post.post.id,
    );
    if (state.currentReaction == null) {
      reactionProvider
          .toggleReaction(
            targetType: ReactionTargetType.post,
            targetId: widget.post.post.id,
            reactionType: ReactionType.love,
          )
          .then((result) {
            if (mounted && result != null && result.success) {
              final newState = reactionProvider.getReactionState(
                ReactionTargetType.post,
                widget.post.post.id,
              );
              context.read<PostProvider>().syncPostReaction(
                postId: widget.post.post.id,
                userReaction: newState.currentReaction?.name,
                reactionsCount: newState.counts,
              );
            }
          });
    }
  }

  void _handleTap() {
    setState(() {
      _isPaused = !_isPaused;
      _showPlayPauseHint = true;

      if (_videoController != null) {
        if (_isPaused) {
          _videoController!.pause();
        } else {
          _videoController!.play();
        }
      } else {
        if (_isPaused) {
          _fallbackProgressController.stop();
        } else {
          _fallbackProgressController.forward();
        }
      }
    });

    // Hide hint after 1.5 seconds
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() => _showPlayPauseHint = false);
      }
    });
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
      _videoController?.setVolume(_isMuted ? 0 : 1);
    });
  }

  Future<void> _toggleFollow() async {
    HapticFeedback.lightImpact();
    final prev = _isFollowing;
    setState(() => _isFollowing = !_isFollowing);
    try {
      final res = await context.read<FollowProvider>().toggleFollow(
        widget.post.post.userId,
      );
      if (!mounted) return;
      if (res != null) {
        setState(() => _isFollowing = res.isFollowed);
      } else {
        setState(() => _isFollowing = prev);
      }
    } catch (_) {
      if (mounted) setState(() => _isFollowing = prev);
    }
  }

  void _showPostMenu() {
    PostBottomSheet.show(
      context: context,
      post: widget.post.post,
      postId: widget.post.post.id,
      userId: widget.post.post.userId,
      currentUserId: widget.currentUserId,
      username: widget.post.username ?? '',
      onEdit: () => PostBottomSheet.navigateToEditPost(context, widget.post),
      onDelete: () async {
        final success = await context.read<PostProvider>().deletePost(
          widget.post.post.id,
        );
        if (success && mounted) {
          AppSnackbar.success('Reel deleted successfully');
        }
      },
      onShare: () {
        PostBottomShareSheet.show(context, widget.post);
      },
      onReport: () {
        PostBottomSheet.showReportDialog(
          context,
          onSubmitted: (reason) async {
            await context.read<PostProvider>().reportPost(
              postId: widget.post.post.id,
              reason: reason,
            );
          },
        );
      },
      onBlock: () async {
        await context.read<FollowProvider>().blockUser(widget.post.post.userId);
      },
      onCopyLink: () async {
        await Clipboard.setData(
          ClipboardData(text: AppLinks.postUrl(widget.post.post.id)),
        );
        if (mounted) {
          AppSnackbar.success('Link copied to clipboard');
        }
      },
    );
  }

  String _formatCount(int count) {
    if (count < 1000) return count.toString();
    if (count < 10000) {
      final formatted = (count / 1000).toStringAsFixed(1);
      return formatted.endsWith('.0')
          ? '${(count / 1000).floor()}K'
          : '${formatted}K';
    }
    if (count < 1000000) return '${(count / 1000).floor()}K';
    return '${(count / 1000000).toStringAsFixed(1)}M';
  }

  void _navigateToComments() {
    HapticFeedback.lightImpact();
    if (widget.post.post.id.isNotEmpty) {
      CommentsBottomSheet.show(
        context: context,
        targetType: 'reel',
        targetId: widget.post.post.id,
        currentUserId: widget.currentUserId,
      );
    } else {
      AppSnackbar.info(title: 'Publish this post to view comments thread');
    }
  }

  void _navigateToProfile() {
    context.pushNamed(
      'otherUserProfileScreen',
      pathParameters: {'userId': widget.post.post.userId},
    );
  }

  Widget _buildReelActionButton({
    required IconData icon,
    required String label,
    Color color = Colors.white,
    required VoidCallback onTap,
  }) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10), // Reduced from 12
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.15), // Softer glass look
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: color,
              size: 24, // Reduced from 28
              shadows: const [
                Shadow(
                  color: Colors.black45,
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              shadows: [
                Shadow(
                  color: Colors.black26,
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final postProvider = context.watch<PostProvider>();
    final post =
        postProvider.getPostById(widget.post.post.id) ?? widget.post.post;
    final isOwnPost = post.userId == widget.currentUserId;
    final hasVideo = _isVideoInitialized && _videoController != null;

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.9,
      color: Colors.black,
      margin: const EdgeInsets.only(bottom: 2),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Full screen reel player
          VisibilityDetector(
            key: Key('reel_${widget.post.post.id}'),
            onVisibilityChanged: (info) {
              if (mounted) {
                final isVisible = info.visibleFraction > 0.5;
                if (isVisible && !_isPaused) {
                  if (hasVideo) {
                    _videoController?.play();
                  } else {
                    _fallbackProgressController.forward();
                  }
                } else {
                  if (hasVideo) {
                    _videoController?.pause();
                  } else {
                    _fallbackProgressController.stop();
                  }
                }
              }
            },
            child: GestureDetector(
              onTap: _handleTap,
              onDoubleTap: _handleDoubleTap,
              child: Container(
                color: Colors.black,
                child: hasVideo
                    ? FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: _videoController!.value.size.width,
                          height: _videoController!.value.size.height,
                          child: VideoPlayer(_videoController!),
                        ),
                      )
                    : _buildFallbackMedia(),
              ),
            ),
          ),

          // Gradient overlays
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.3),
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.5),
                  ],
                  stops: const [0.0, 0.3, 0.7, 1.0],
                ),
              ),
            ),
          ),

          // Media progress indicator
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              top: false,
              child: hasVideo
                  ? VideoProgressIndicator(
                      _videoController!,
                      allowScrubbing: true,
                      colors: VideoProgressColors(
                        playedColor: theme.colorScheme.primary,
                        backgroundColor: Colors.white24,
                        bufferedColor: Colors.white54,
                      ),
                    )
                  : AnimatedBuilder(
                      animation: _fallbackProgressController,
                      builder: (context, child) {
                        return FuturisticLinearLoadingIndicator(
                          value: _fallbackProgressController.value,
                          backgroundColor: Colors.white24,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            theme.colorScheme.primary,
                          ),
                        );
                      },
                    ),
            ),
          ),

          // Play/Pause hint overlay
          if (_showPlayPauseHint)
            IgnorePointer(
              child: Center(
                child: AnimatedOpacity(
                  opacity: _showPlayPauseHint ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 300),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isPaused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      color: Colors.white,
                      size: 50,
                    ),
                  ),
                ),
              ),
            ),

          // Double-Tap TikTok Heart Burst Animation
          if (_showDoubleTapHeart)
            IgnorePointer(
              child: Center(
                child: ScaleTransition(
                  scale: TweenSequence<double>([
                    TweenSequenceItem(
                      tween: Tween(
                        begin: 0.0,
                        end: 1.3,
                      ).chain(CurveTween(curve: Curves.easeOutBack)),
                      weight: 50,
                    ),
                    TweenSequenceItem(
                      tween: Tween(
                        begin: 1.3,
                        end: 0.0,
                      ).chain(CurveTween(curve: Curves.easeInBack)),
                      weight: 50,
                    ),
                  ]).animate(_heartAnimController),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.5),
                          blurRadius: 40,
                          spreadRadius: 10,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Color(0xFFEF4444),
                      size: 110,
                    ),
                  ),
                ),
              ),
            ),

          // Removed top bar to prevent duplication with FeedHeader

          // Watermark of real owner for reposted reels
          if ((widget.post.post.repostedByUsername != null &&
                  widget.post.post.repostedByUsername!.isNotEmpty) ||
              widget.post.post.sourceType == 'repost')
            Positioned(
              top: 54,
              right: 16,
              child: OriginalOwnerWatermark(
                post: widget.post.post,
                isFloating: false,
                isCompact: true,
              ),
            ),

          // Bottom info section
          Positioned(
            bottom: 100,
            left: 16,
            right: 80,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.post.post.isSponsored &&
                    widget.post.post.adData != null) ...[
                  _buildAdActionBar(context, widget.post.post.adData!),
                  const SizedBox(height: 12),
                ],
                // Repost indicator if this reel was reposted
                if (widget.post.post.repostedByUsername != null &&
                    widget.post.post.repostedByUsername!.isNotEmpty) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.7),
                        width: 0.9,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF10B981,
                          ).withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.repeat_rounded,
                          size: 13,
                          color: Color(0xFF10B981),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '${widget.post.post.repostedByUsername} reposted',
                            style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                              letterSpacing: 0.3,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                // User info row
                Row(
                  children: [
                    // Avatar with ring
                    GestureDetector(
                      onTap: _navigateToProfile,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: ClipOval(
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: IgnorePointer(child: _buildAvatar()),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Username and follow button
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: _navigateToProfile,
                            child: Text(
                              (widget.post.displayName?.isNotEmpty == true)
                                  ? widget.post.displayName!
                                  : (widget.post.username ?? 'user'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                shadows: [
                                  Shadow(
                                    color: Colors.black26,
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (widget.post.displayName?.isNotEmpty == true &&
                              widget.post.displayName != widget.post.username)
                            GestureDetector(
                              onTap: _navigateToProfile,
                              child: Text(
                                '@${widget.post.username}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black26,
                                      blurRadius: 2,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    if (!isOwnPost)
                      GestureDetector(
                        onTap: _toggleFollow,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _isFollowing
                                ? Colors.transparent
                                : Theme.of(context).colorScheme.primary,
                            border: _isFollowing
                                ? Border.all(color: Colors.white, width: 1.5)
                                : null,
                            borderRadius: BorderRadius.circular(25),
                          ),
                          child: Text(
                            _isFollowing ? 'Following' : 'Follow',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 12),

                // Caption
                if (post.caption?.isNotEmpty == true)
                  Container(
                    padding: EdgeInsets.zero,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: PostCaption(
                      text: post.caption!,
                      hashtags: post.hashtags,
                      mentions: post.mentionedUsernames,
                      isExpanded: _isCaptionExpanded,
                      onExpandToggle: () => setState(
                        () => _isCaptionExpanded = !_isCaptionExpanded,
                      ),
                      maxLines: 3,
                      textStyle: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        height: 1.3,
                        shadows: [
                          Shadow(
                            color: Colors.black45,
                            blurRadius: 4,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),

          // Right side action buttons
          Positioned(
            right: 16,
            bottom: 100,
            child: Column(
              children: [
                LikeDislikeButton(
                  key: ValueKey('reel_like_${post.id}'),
                  targetType: ReactionTargetType.post,
                  targetId: post.id,
                  size: 26,
                  initialReaction: ReactionType.tryFromString(
                    post.userReaction,
                  ),
                  initialLikeCount: post.likesCount,
                  isVertical: true,
                ),
                const SizedBox(height: 12),
                Builder(
                  builder: (context) {
                    final commentCount = context
                        .watch<CommentProvider>()
                        .getCommentCount(post.id, post.commentsCount);
                    return _buildReelActionButton(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: _formatCount(commentCount),
                      onTap: widget.onCommentPressed ?? _navigateToComments,
                    );
                  },
                ),
                const SizedBox(height: 12),
                _buildReelActionButton(
                  icon: Icons.send_rounded,
                  label: _formatCount(post.sharesCount),
                  onTap: () {
                    PostBottomShareSheet.show(
                      context,
                      widget.post.copyWith(post: post),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Theme(
                  data: Theme.of(context).copyWith(
                    colorScheme: Theme.of(context).colorScheme.copyWith(
                      primary: Colors.white, // Active color
                      onSurfaceVariant: Colors.white, // Inactive color
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black45,
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: SaveButton(
                      key: ValueKey('reel_save_${post.id}'),
                      postId: post.id,
                      initialSaved: post.hasSaved,
                      count: post.savesCount,
                      showCount: false,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Mute/Unmute button
                GestureDetector(
                  onTap: _toggleMute,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10), // Matches new size
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _isMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          color: Colors.white,
                          size: 24, // Matches new icon size
                          shadows: const [
                            Shadow(
                              color: Colors.black45,
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),
                if (widget.post.post.isShared &&
                    widget.post.post.sourceId != null) ...[
                  _buildReelActionButton(
                    icon: Icons.open_in_new_rounded,
                    label: '',
                    onTap: () => PostSourceHelper.navigateToSourceDetail(
                      context,
                      widget.post.post.postType.name,
                      widget.post.post.sourceId!,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (widget.post.post.includeCalendar) ...[
                    _buildReelActionButton(
                      icon: Icons.calendar_month_rounded,
                      label: '',
                      onTap: () {
                        final source = widget.post.post.postType.name;
                        final sourceId = widget.post.post.sourceId;
                        if (sourceId != null) {
                          PostSourceHelper.showCalendarPopup(
                            context,
                            source,
                            sourceId,
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (widget.post.post.includeGallery) ...[
                    _buildReelActionButton(
                      icon: Icons.photo_library_outlined,
                      label: '',
                      onTap: () {
                        final source = widget.post.post.postType.name;
                        final sourceId = widget.post.post.sourceId;
                        if (sourceId != null) {
                          PostSourceHelper.showMediaGalleryPopup(
                            context,
                            source,
                            sourceId,
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
                _buildReelActionButton(
                  icon: Icons.more_horiz_rounded,
                  label: '',
                  onTap: _showPostMenu,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    final theme = Theme.of(context);

    if (_validAvatarUrl != null) {
      return EnhancedMediaDisplay(
        mediaFiles: [
          EnhancedMediaFile.fromUrl(id: 'avatar', url: _validAvatarUrl!),
        ],
        config: const MediaDisplayConfig(
          layoutMode: MediaLayoutMode.single,
          mediaBucket: MediaBucket.userAvatars,
          showDate: false,
          showFileName: false,
          showFileSize: false,
          allowDelete: false,
          allowFullScreen: false,
          enableAnimations: false,
          borderRadius: 0,
          transparentBackground: true,
          maxHeight: 40,
        ),
      );
    } else {
      return _buildAvatarPlaceholder(theme);
    }
  }

  Widget _buildAvatarPlaceholder(ThemeData theme) {
    return Container(
      color: theme.colorScheme.primaryContainer,
      child: Center(
        child: Text(
          (widget.post.username ?? '').isNotEmpty
              ? widget.post.username![0].toUpperCase()
              : '?',
          style: TextStyle(
            color: theme.colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
    );
  }

  bool _isVideoPath(String pathOrUrl) {
    final clean = pathOrUrl.split('?').first.toLowerCase();
    return clean.endsWith('.mp4') ||
        clean.endsWith('.mov') ||
        clean.endsWith('.avi') ||
        clean.endsWith('.webm') ||
        clean.endsWith('.mkv') ||
        clean.endsWith('.3gp') ||
        clean.endsWith('.m4v');
  }

  Widget _buildBlurredBackground(String url) {
    if (url.trim().isEmpty || _isVideoPath(url)) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black, Colors.grey.shade900, Colors.black],
          ),
        ),
      );
    }

    if (url.startsWith('http') || url.startsWith('https')) {
      return _buildBlurredImage(
        Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(color: Colors.black),
        ),
      );
    } else if (url.startsWith('file://') || url.startsWith('/')) {
      String path = url.startsWith('file://')
          ? Uri.parse(url).toFilePath()
          : url;
      if (_isVideoPath(path)) {
        return Container(color: Colors.black);
      }
      return _buildBlurredImage(
        Image.file(
          File(path),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(color: Colors.black),
        ),
      );
    } else {
      return FutureBuilder<String?>(
        future: _mediaService.resolveUrl(url, MediaBucket.socialMedia),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Container(color: Colors.black);
          }
          if (snapshot.hasData && snapshot.data != null) {
            String resolved = snapshot.data!;
            if (resolved.trim().isEmpty || _isVideoPath(resolved)) {
              return Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black, Colors.grey.shade900, Colors.black],
                  ),
                ),
              );
            }
            if (resolved.startsWith('http') || resolved.startsWith('https')) {
              return _buildBlurredImage(
                Image.network(
                  resolved,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(color: Colors.black),
                ),
              );
            } else {
              String path = resolved.startsWith('file://')
                  ? Uri.parse(resolved).toFilePath()
                  : resolved;
              if (_isVideoPath(path)) {
                return Container(color: Colors.black);
              }
              return _buildBlurredImage(
                Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(color: Colors.black),
                ),
              );
            }
          }
          return Container(color: Colors.black);
        },
      );
    }
  }

  Widget _buildBlurredImage(Widget image) {
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(color: Colors.black.withValues(alpha: 0.6)),
        ),
      ],
    );
  }

  Widget _buildFallbackMedia() {
    final post = widget.post.post;
    if (post.media.isNotEmpty) {
      final mediaFiles = post.media
          .map(
            (m) => EnhancedMediaFile.fromUrl(
              id: m.id.isNotEmpty ? m.id : m.url,
              url: m.url,
              thumbnailUrl: m.thumbnail,
            ),
          )
          .toList();

      final firstMedia = mediaFiles.first;
      final bgUrl =
          (firstMedia.thumbnailUrl != null &&
              firstMedia.thumbnailUrl!.trim().isNotEmpty &&
              !_isVideoPath(firstMedia.thumbnailUrl!))
          ? firstMedia.thumbnailUrl!
          : (firstMedia.type != MediaFileType.video &&
                    !_isVideoPath(firstMedia.url)
                ? firstMedia.url
                : '');

      return Stack(
        fit: StackFit.expand,
        children: [
          _buildBlurredBackground(bgUrl),
          Center(
            child: _hasVideoError
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        color: Colors.white54,
                        size: 48,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Unable to play video',
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: Colors.white70),
                      ),
                    ],
                  )
                : EnhancedMediaDisplay(
                    mediaFiles: mediaFiles,
                    config: const MediaDisplayConfig(
                      layoutMode: MediaLayoutMode.carousel,
                      mediaBucket: MediaBucket.socialMedia,
                      allowFullScreen: false,
                      allowDelete: false,
                      showDate: false,
                    ),
                  ),
          ),
        ],
      );
    }

    // For text/poll posts with no media
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.indigo.shade900, Colors.purple.shade900],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              post.postType == PostType.poll
                  ? Icons.poll_rounded
                  : Icons.article_rounded,
              size: 80,
              color: Colors.white24,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdActionBar(BuildContext context, AdData adData) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0, right: 32.0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.25),
                width: 1,
              ),
              borderRadius: BorderRadius.circular(32),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () async {
                  if (adData.ctaUrl != null && adData.ctaUrl!.isNotEmpty) {
                    final url = Uri.parse(adData.ctaUrl!);
                    try {
                      await launchUrl(
                        url,
                        mode: LaunchMode.externalApplication,
                      );
                    } catch (e) {
                      logE('Failed to launch URL: $e');
                    }
                  }
                },
                borderRadius: BorderRadius.circular(32),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.link_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (adData.advertiserName ?? 'Sponsored')
                                  .toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              adData.ctaText ?? 'Learn More',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
