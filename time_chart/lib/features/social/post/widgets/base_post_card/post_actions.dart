import 'package:time_chart/features/social/views/bottom_sheets/post_analytics_bottom_sheet.dart';
import 'package:time_chart/features/social/views/bottom_sheets/public_post_telemetry_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/social/reactions/widgets/reaction_button.dart';
import 'package:time_chart/features/social/saves/widgets/save_sbutton.dart';
import 'package:time_chart/features/social/reactions/models/reactions_model.dart';
import 'package:time_chart/features/social/reactions/providers/reaction_provider.dart';
import 'package:time_chart/features/social/saves/providers/save_provider.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';
import 'package:time_chart/features/social/create_post/screens/create_post_screen.dart';

import '../helper/post_bottom_share_sheet.dart';
import '../../models/post_model.dart';
import '../../providers/post_provider.dart';

class PostActions extends StatefulWidget {
  final FeedPost post;
  final bool hasReacted;
  final String? userReaction;
  final int reactionsCount;
  final int commentsCount;
  final int savesCount;
  final int viewsCount;
  final VoidCallback onCommentPressed;
  final Function(Offset, Size)? onReactionLongPress;
  final VoidCallback? onViewsPressed;
  final VoidCallback? onSourceDetailTap;
  final VoidCallback? onCalendarTap;
  final VoidCallback? onGalleryTap;
  final String? postType;

  const PostActions({
    super.key,
    required this.post,
    required this.hasReacted,
    this.userReaction,
    required this.reactionsCount,
    required this.commentsCount,
    required this.savesCount,
    this.viewsCount = 0,
    required this.onCommentPressed,
    this.onViewsPressed,
    this.onReactionLongPress,
    this.onSourceDetailTap,
    this.onCalendarTap,
    this.onGalleryTap,
    this.postType,
  });

  @override
  State<PostActions> createState() => _PostActionsState();
}

class _PostActionsState extends State<PostActions> {
  @override
  void initState() {
    super.initState();
    _initProviders();
  }

  @override
  void didUpdateWidget(covariant PostActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.post.post.id != oldWidget.post.post.id) {
      _initProviders();
    }
  }

  void _initProviders() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final postId = widget.post.post.id;
        final reactionProvider = context.read<ReactionProvider>();
        // Always call initializePostState — the provider now merges counts
        // into existing state if it was created with empty counts (batch init).
        final counts = {
          'like': widget.post.post.likesCount,
          'total': widget.post.post.likesCount,
        };
        reactionProvider.initializePostState(
          postId: postId,
          reactionsCount: counts,
          userReaction: widget.userReaction ?? widget.post.userReaction,
        );

        final saveProvider = context.read<SaveProvider>();
        if (!saveProvider.hasButtonState(postId)) {
          saveProvider.initializePostSaveState(
            postId,
            widget.post.post.hasSaved,
          );
        }

        final commentProvider = context.read<CommentProvider>();
        commentProvider.initializeCommentCount(postId, widget.commentsCount);
      }
    });
  }

  String _getSourceLabel(String source) {
    final s = source.toLowerCase();
    if (s.contains('bucket')) return 'Bucket';
    if (s.contains('goal')) return 'Goal';
    if (s.contains('week')) return 'Week Task';
    if (s.contains('day') || s.contains('task')) return 'Day Task';
    if (s.contains('diary')) return 'Diary';
    return 'Detail';
  }

  String _formatCount(int count) {
    if (count <= 0) return '0';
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final postId = widget.post.post.id;

    final postProvider = context.watch<PostProvider>();
    final currentPost = postProvider.getPostById(postId) ?? widget.post.post;

    // Reactively watch live provider state
    final reactionProvider = context.watch<ReactionProvider>();
    final reactionState = reactionProvider.getReactionState(
      ReactionTargetType.post,
      postId,
    );

    // Use provider counts when they are populated (they may be empty if only
    // batch-initialised with user-reaction but no counts yet).
    final hasLiveCounts = reactionState.counts.isNotEmpty;

    final effectiveUserReaction =
        reactionState.currentReaction?.name ??
        (widget.userReaction ?? widget.post.userReaction);
    final effectiveLikeCount = hasLiveCounts
        ? (reactionState.counts['total'] ??
              reactionState.counts[ReactionType.like.name] ??
              currentPost.likesCount)
        : currentPost.likesCount;

    final commentProvider = context.watch<CommentProvider>();
    final commentCount = commentProvider.getCommentCount(
      postId,
      currentPost.commentsCount,
    );

    final saveProvider = context.watch<SaveProvider>();
    final isSaved = saveProvider.hasButtonState(postId)
        ? saveProvider.isPostSaved(postId)
        : currentPost.hasSaved;

    String? currentUserId;
    try {
      currentUserId = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {}
    // Check if current user is the original creator or the reposter
    final bool isMyPost =
        currentUserId != null &&
        (currentPost.userId == currentUserId ||
            currentPost.repostedByUserId == currentUserId ||
            currentPost.originalAuthorUserId == currentUserId);

    // Check if current user has already reposted this post
    final bool alreadyReposted =
        currentPost.hasReposted ||
        postProvider.hasUserReposted(postId) ||
        (currentUserId != null &&
            currentPost.repostedByUserId == currentUserId);

    // Show repost option ONLY when user did not post and did not repost
    final bool canRepost =
        !isMyPost &&
        !alreadyReposted &&
        currentPost.allowReposts &&
        !currentPost.isStory &&
        currentPost.postType != PostType.story;

    final repostsCount = currentPost.repostsCount;
    final sharesCount = currentPost.sharesCount;
    final savesCount = currentPost.savesCount;

    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Instagram Heart / Like Button
                    ReactionButton(
                      key: ValueKey('like_btn_$postId'),
                      targetType: ReactionTargetType.post,
                      targetId: postId,
                      size: 23,
                      style: ReactionButtonStyle.instagram,
                      initialReaction: ReactionType.tryFromString(
                        effectiveUserReaction,
                      ),
                      initialCount: effectiveLikeCount,
                      showCount: true,
                      activeColor: const Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 8),

                    // Comment button & count
                    InkWell(
                      onTap: widget.onCommentPressed,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              commentCount > 0
                                  ? Icons.chat_bubble_rounded
                                  : Icons.chat_bubble_outline_rounded,
                              size: 22,
                              color: commentCount > 0
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.65,
                                    ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatCount(commentCount),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: commentCount > 0
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: commentCount > 0 ? 1.0 : 0.65,
                                ),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Repost Button: only show if user has not posted it and has not already reposted it
                    if (canRepost) ...[
                      InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CreatePostScreen(
                                currentUserId: currentUserId ?? '',
                                repostPost: currentPost,
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.repeat_rounded,
                                size: 22,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.65,
                                ),
                              ),
                              if (repostsCount > 0) ...[
                                const SizedBox(width: 4),
                                Text(
                                  _formatCount(repostsCount),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.65),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],

                    // Share button
                    InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        PostBottomShareSheet.show(
                          context,
                          widget.post.copyWith(post: currentPost),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.send_rounded,
                              size: 22,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.65,
                              ),
                            ),
                            if (sharesCount > 0) ...[
                              const SizedBox(width: 4),
                              Text(
                                _formatCount(sharesCount),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.65,
                                  ),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Views & Telemetry Button
                    InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        if (widget.onViewsPressed != null) {
                          widget.onViewsPressed!();
                        } else {
                          final isOwner =
                              currentUserId != null &&
                              currentUserId == currentPost.userId;
                          if (isOwner) {
                            PostAnalyticsBottomSheet.show(
                              context: context,
                              postId: currentPost.id,
                              postOwnerId: currentPost.userId,
                              currentUserId: currentUserId,
                              post: currentPost,
                            );
                          } else {
                            PublicPostTelemetryBottomSheet.show(
                              context: context,
                              postId: currentPost.id,
                            );
                          }
                        }
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bar_chart_rounded,
                              size: 22,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.65,
                              ),
                            ),
                            if (currentPost.viewsCount > 0 ||
                                widget.viewsCount > 0) ...[
                              const SizedBox(width: 4),
                              Text(
                                _formatCount(
                                  currentPost.viewsCount > 0
                                      ? currentPost.viewsCount
                                      : widget.viewsCount,
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.65,
                                  ),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),

            // Source / Detail Screen Button in same row
            if (widget.onSourceDetailTap != null &&
                widget.postType != null) ...[
              _buildActionButton(
                icon: Icons.open_in_new_rounded,
                onPressed: widget.onSourceDetailTap!,
                tooltip: _getSourceLabel(widget.postType!),
                color: theme.colorScheme.primary,
              ),
              if (widget.post.post.includeCalendar &&
                  widget.onCalendarTap != null) ...[
                const SizedBox(width: 2),
                _buildActionButton(
                  icon: Icons.calendar_month_rounded,
                  onPressed: widget.onCalendarTap!,
                  tooltip: 'View Calendar',
                  color: theme.colorScheme.secondary,
                ),
              ],
              if (widget.post.post.includeGallery &&
                  widget.onGalleryTap != null) ...[
                const SizedBox(width: 2),
                _buildActionButton(
                  icon: Icons.photo_library_outlined,
                  onPressed: widget.onGalleryTap!,
                  tooltip: 'View Feedback Gallery',
                  color: const Color(0xFF4FACFE),
                ),
              ],
              const SizedBox(width: 2),
            ],

            // Save / Bookmark button
            SaveButton(
              key: ValueKey('save_$postId'),
              postId: postId,
              initialSaved: isSaved,
              count: savesCount,
              showCount: true,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required VoidCallback onPressed,
    required String tooltip,
    String? label,
    Color? color,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color:
                  color ?? theme.colorScheme.onSurface.withValues(alpha: 0.65),
            ),
            if (label != null) ...[
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color:
                      color ??
                      theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
