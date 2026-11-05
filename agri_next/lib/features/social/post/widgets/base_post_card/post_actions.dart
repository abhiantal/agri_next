import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:agri_next/features/social/reactions/widgets/reaction_button.dart';
import 'package:agri_next/features/social/saves/widgets/save_sbutton.dart';
import 'package:agri_next/features/social/reactions/models/reactions_model.dart';
import 'package:agri_next/features/social/reactions/providers/reaction_provider.dart';
import 'package:agri_next/features/social/saves/providers/save_provider.dart';
import 'package:agri_next/features/social/comments/providers/comment_provider.dart';

import '../helper/post_bottom_share_sheet.dart';
import '../../models/post_model.dart';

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

class _PostActionsState extends State<PostActions>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final postId = widget.post.post.id;
        final reactionProvider = context.read<ReactionProvider>();
        // Always call initializePostState — the provider now merges counts
        // into existing state if it was created with empty counts (batch init).
        final counts = {
          'like': widget.post.post.likesCount,
          'dislike': (widget.post.post.reactionsCountRaw?['dislike'] as num?)?.toInt() ?? 0,
          'total': widget.post.post.likesCount +
              ((widget.post.post.reactionsCountRaw?['dislike'] as num?)?.toInt() ?? 0),
        };
        reactionProvider.initializePostState(
          postId: postId,
          reactionsCount: counts,
          userReaction: widget.userReaction ?? widget.post.userReaction,
        );

        final saveProvider = context.read<SaveProvider>();
        if (!saveProvider.hasButtonState(postId)) {
          saveProvider.initializePostSaveState(postId, widget.post.post.hasSaved);
        }

        final commentProvider = context.read<CommentProvider>();
        commentProvider.initializeCommentCount(postId, widget.commentsCount);
      }
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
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

    // Reactively watch live provider state
    final reactionProvider = context.watch<ReactionProvider>();
    final reactionState = reactionProvider.getReactionState(ReactionTargetType.post, postId);

    // Use provider counts when they are populated (they may be empty if only
    // batch-initialised with user-reaction but no counts yet).
    final hasLiveCounts = reactionState.counts.isNotEmpty;

    final effectiveUserReaction = reactionState.currentReaction?.name
        ?? (widget.userReaction ?? widget.post.userReaction);
    final effectiveLikeCount = hasLiveCounts
        ? (reactionState.counts[ReactionType.like.name] ?? 0)
        : widget.post.post.likesCount;
    final effectiveDislikeCount = hasLiveCounts
        ? (reactionState.counts[ReactionType.dislike.name] ?? 0)
        : ((widget.post.post.reactionsCountRaw?['dislike'] as num?)?.toInt() ?? 0);

    final commentProvider = context.watch<CommentProvider>();
    final commentCount = commentProvider.getCommentCount(postId, widget.commentsCount);

    final saveProvider = context.watch<SaveProvider>();
    final isSaved = saveProvider.hasButtonState(postId)
        ? saveProvider.isPostSaved(postId)
        : widget.post.post.hasSaved;

    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Like / Dislike button & count
            LikeDislikeButton(
              key: ValueKey('like_dislike_$postId'),
              targetType: ReactionTargetType.post,
              targetId: postId,
              size: 22,
              initialReaction: ReactionType.tryFromString(effectiveUserReaction),
              initialLikeCount: effectiveLikeCount,
              initialDislikeCount: effectiveDislikeCount,
              isVertical: false,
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

            // Share button
            InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                PostBottomShareSheet.show(context, widget.post);
              },
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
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
                  ],
                ),
              ),
            ),

            const Spacer(),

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
