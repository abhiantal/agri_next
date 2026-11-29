// ============================================================
// FILE: lib/features/social/post/widgets/post_card/image_post_card.dart
// PURPOSE: Instagram-style Pure Image Post Card
// FEATURES:
//   - Multi-photo carousel with animated page indicator dots
//   - Double-tap to like with bursting heart overlay animation
//   - Responsive high-fidelity aspect ratio & clean margins
//   - Zero video controls or unnecessary toolbars
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../../media_utility/media_display.dart';
import '../../models/post_model.dart';
import '../../providers/post_provider.dart';
import '../base_post_card.dart';
import '../helper/post_caption.dart';
import '../../../reactions/models/reactions_model.dart';
import '../../../reactions/providers/reaction_provider.dart';

class ImagePostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;

  const ImagePostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
  });

  @override
  State<ImagePostCard> createState() => _ImagePostCardState();
}

class _ImagePostCardState extends State<ImagePostCard>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  bool _showHeartAnimation = false;
  late AnimationController _heartController;
  late Animation<double> _heartScaleAnimation;
  late Animation<double> _heartOpacityAnimation;

  @override
  void initState() {
    super.initState();
    _heartController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _heartScaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.0,
          end: 1.25,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.25,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
    ]).animate(_heartController);

    _heartOpacityAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 1.0), weight: 40),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
    ]).animate(_heartController);

    _heartController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _showHeartAnimation = false);
      }
    });
  }

  @override
  void dispose() {
    _heartController.dispose();
    super.dispose();
  }

  Future<void> _handleDoubleTapLike() async {
    HapticFeedback.mediumImpact();
    setState(() => _showHeartAnimation = true);
    _heartController.forward(from: 0.0);

    // Trigger like via ReactionProvider if not already reacted
    final reactionProvider = context.read<ReactionProvider>();
    final liveState = reactionProvider.getReactionState(
      ReactionTargetType.post,
      widget.post.post.id,
    );
    final hasActive =
        liveState.currentReaction != null ||
        (widget.post.userReaction?.isNotEmpty == true);
    if (!hasActive) {
      final res = await reactionProvider.togglePostLike(widget.post.post.id);
      if (mounted && res != null && res.success) {
        try {
          final updated = reactionProvider.getReactionState(
            ReactionTargetType.post,
            widget.post.post.id,
          );
          context.read<PostProvider>().syncPostReaction(
            postId: widget.post.post.id,
            userReaction: updated.currentReaction?.name,
            reactionsCount: updated.counts,
          );
        } catch (_) {}
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaList = widget.post.post.media;

    final mediaFiles = mediaList
        .map(
          (m) => EnhancedMediaFile.fromUrl(
            id: m.id.isNotEmpty ? m.id : m.url,
            url: m.url,
            fileName: m.url.split('/').last,
            thumbnailUrl: m.thumbnail,
          ),
        )
        .toList();

    return BasePostCard(
      post: widget.post,
      currentUserId: widget.currentUserId,
      onTap: widget.onTap,
      onCommentPressed: widget.onCommentPressed,
      onMenuPressed: widget.onMenuPressed,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Post caption
          if (widget.post.post.caption?.isNotEmpty == true)
            PostCaption(
              text: widget.post.post.caption!,
              hashtags: widget.post.post.hashtags,
              mentions: widget.post.post.mentionedUsernames,
              isExpanded: _isExpanded,
              onExpandToggle: () => setState(() => _isExpanded = !_isExpanded),
              maxLines: widget.isInDetailView ? null : 2,
            ),

          // Main Instagram-style Photo / Carousel
          if (mediaFiles.isNotEmpty)
            GestureDetector(
              onDoubleTap: _handleDoubleTapLike,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ClipRect(
                    child: EnhancedMediaDisplay(
                      mediaFiles: mediaFiles,
                      config: MediaDisplayConfig(
                        layoutMode: mediaFiles.length == 1
                            ? MediaLayoutMode.single
                            : MediaLayoutMode.carousel,
                        mediaBucket: widget.post.post.mediaBucket,
                        allowFullScreen: true,
                        allowDelete: false,
                        showDate: false,
                        transparentBackground: true,
                        borderRadius: 0,
                        maxHeight: 520,
                      ),
                    ),
                  ),

                  // Double Tap Heart Animation
                  if (_showHeartAnimation)
                    AnimatedBuilder(
                      animation: _heartController,
                      builder: (context, _) {
                        return Opacity(
                          opacity: _heartOpacityAnimation.value,
                          child: Transform.scale(
                            scale: _heartScaleAnimation.value,
                            child: Container(
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black38,
                                    blurRadius: 20,
                                    spreadRadius: 4,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.favorite_rounded,
                                size: 90,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
