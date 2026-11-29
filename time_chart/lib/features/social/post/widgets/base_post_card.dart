import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/social/views/bottom_sheets/post_analytics_bottom_sheet.dart';
import 'package:time_chart/features/social/views/bottom_sheets/public_post_telemetry_bottom_sheet.dart';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/features/social/reactions/models/reactions_model.dart';
import 'package:time_chart/features/social/reactions/providers/reaction_provider.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/features/social/reactions/widgets/reaction_picker.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';

import '../models/post_model.dart';
import 'base_post_card/post_header.dart';
import 'helper/post_ad_badge.dart';
import 'helper/original_owner_watermark.dart';
import 'base_post_card/post_actions.dart';
import 'helper/post_bottom_menu_sheet.dart';
import 'helper/post_bottom_share_sheet.dart';
import 'helper/post_source_helper.dart';
import '../../comments/bottom_sheets/comments_bottom_sheet.dart';

class BasePostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final Widget content;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;
  final EdgeInsetsGeometry margin;

  const BasePostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    required this.content,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
    this.margin = EdgeInsets.zero,
  });

  @override
  State<BasePostCard> createState() => _BasePostCardState();
}

class _BasePostCardState extends State<BasePostCard> {
  bool _isPressed = false;

  @override
  void dispose() {
    super.dispose();
  }

  void _navigateToProfile([String? targetUserId]) {
    final uid = targetUserId ?? widget.post.post.userId;
    if (uid.isNotEmpty) {
      context.pushNamed(
        'otherUserProfileScreen',
        pathParameters: {'userId': uid},
      );
    }
  }

  void _navigateToComments() {
    HapticFeedback.lightImpact();
    if (widget.post.post.id.isNotEmpty) {
      CommentsBottomSheet.show(
        context: context,
        targetType: 'post',
        targetId: widget.post.post.id,
        currentUserId: widget.currentUserId,
      );
    } else {
      AppSnackbar.info(title: 'Publish this post to view comments thread');
    }
  }

  void _showReactionPicker(
    BuildContext context,
    Offset offset,
    Size size,
    String postId,
  ) {
    showDialog(
      context: context,
      barrierColor: Colors.transparent,
      useRootNavigator: false,
      builder: (context) => ReactionPicker(
        anchorOffset: offset,
        anchorSize: size,
        currentReaction: ReactionType.tryFromString(widget.post.userReaction),
        onReactionSelected: (reaction) {
          context.read<ReactionProvider>().togglePostReaction(
            postId: postId,
            reactionType: reaction,
          );
        },
      ),
    );
  }

  void _showPostMenu(BuildContext context) {
    final post = widget.post.post;
    final bool isRepost = post.isRepost;
    final String effectiveUserId =
        (isRepost &&
            post.repostedByUserId != null &&
            post.repostedByUserId!.isNotEmpty)
        ? post.repostedByUserId!
        : post.userId;
    final String effectiveUsername =
        (isRepost &&
            post.repostedByUsername != null &&
            post.repostedByUsername!.isNotEmpty)
        ? post.repostedByUsername!
        : (widget.post.username ?? post.username ?? '');

    PostBottomSheet.show(
      context: context,
      post: post,
      postId: post.id,
      userId: effectiveUserId,
      currentUserId: widget.currentUserId,
      username: effectiveUsername,
      onEdit: isRepost
          ? null
          : () => PostBottomSheet.navigateToEditPost(context, widget.post),
      onDelete: () async {
        final success = await context.read<PostProvider>().deletePost(post.id);
        if (success && context.mounted) {
          AppSnackbar.success(
            isRepost
                ? 'Repost removed successfully'
                : 'Post deleted successfully',
          );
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
              postId: post.id,
              reason: reason,
            );
          },
        );
      },
      onBlock: () async {
        await context.read<FollowProvider>().blockUser(post.userId);
      },
      onCopyLink: () async {
        await Clipboard.setData(ClipboardData(text: AppLinks.postUrl(post.id)));
        if (context.mounted) {
          AppSnackbar.success('Link copied to clipboard');
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final post = widget.post.post;
    final bool isRepost = post.isRepost;

    // Header profile data resolution:
    // When this post is a repost, the card header displays the REPOSTER (who shared it onto the feed)
    final String headerUserId =
        (isRepost &&
            post.repostedByUserId != null &&
            post.repostedByUserId!.isNotEmpty)
        ? post.repostedByUserId!
        : post.userId;
    final String headerUsername =
        (isRepost &&
            post.repostedByUsername != null &&
            post.repostedByUsername!.isNotEmpty)
        ? post.repostedByUsername!
        : (widget.post.username ?? post.username ?? '');
    final String? headerDisplayName =
        (isRepost &&
            post.repostedByDisplayName != null &&
            post.repostedByDisplayName!.isNotEmpty)
        ? post.repostedByDisplayName
        : (widget.post.displayName ?? post.displayName);
    final String? headerProfileUrl =
        (isRepost &&
            post.repostedByProfileUrl != null &&
            post.repostedByProfileUrl!.isNotEmpty)
        ? post.repostedByProfileUrl
        : (widget.post.profileUrl ?? post.profileUrl);
    final DateTime headerCreatedAt = (isRepost && post.repostedAt != null)
        ? post.repostedAt!
        : post.publishedAt;
    final bool isOwnPost = headerUserId == widget.currentUserId;

    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        margin: widget.margin,
        transform: Matrix4.diagonal3Values(
          _isPressed ? 0.98 : 1.0,
          _isPressed ? 0.98 : 1.0,
          1.0,
        ),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.zero,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (post.isPinned)
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 10, right: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.12,
                        ),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.3,
                          ),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.push_pin_rounded,
                            size: 12,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Pinned',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (isRepost)
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 10, right: 16),
                child: Row(
                  children: [
                    const Icon(
                      Icons.repeat_rounded,
                      size: 14,
                      color: Color(0xFF10B981),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        (post.originalAuthorUsername != null &&
                                post.originalAuthorUsername!.isNotEmpty)
                            ? 'Reposted from @${post.originalAuthorUsername}'
                            : (headerUserId == widget.currentUserId
                                  ? 'You reposted'
                                  : '$headerUsername reposted'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF10B981),
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            if (post.repostQuote != null &&
                post.repostQuote!.trim().isNotEmpty &&
                post.repostQuote!.trim() != (post.caption ?? '').trim())
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF06B6D4).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF06B6D4).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.format_quote_rounded,
                        size: 16,
                        color: Color(0xFF06B6D4),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          post.repostQuote!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            PostHeader(
              userId: headerUserId,
              username: headerUsername,
              displayName: headerDisplayName,
              profileUrl: headerProfileUrl,
              createdAt: headerCreatedAt,
              isEdited: post.isEdited,
              isOwnPost: isOwnPost,
              isVerified: post.isVerified,
              visibility: post.effectiveVisibility,
              isSponsored: post.adData != null && !post.isAdExpired,
              contentType: post.postType.name,
              onAvatarTap: () => _navigateToProfile(headerUserId),
              onUsernameTap: () => _navigateToProfile(headerUserId),
              onMenuTap: widget.onMenuPressed ?? () => _showPostMenu(context),
              onLongPress: widget.onTap,
              onPostTypeTap: (post.isShared && post.sourceId != null)
                  ? () => PostSourceHelper.navigateToSourceDetail(
                      context,
                      widget.post.post.postType.name,
                      widget.post.post.sourceId!,
                    )
                  : null,
            ),

            // Media Content
            ClipRect(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  widget.content,

                  // Original Creator Attribution Watermark for Reposts / Remixes
                  OriginalOwnerWatermark(post: post),

                  // Integrated Ad Overlay
                  if (post.isSponsored &&
                      post.adData != null &&
                      !post.isAdExpired &&
                      post.postType != PostType.advertisement)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: PostAdBadge(postId: post.id, adData: post.adData),
                    ),
                ],
              ),
            ),

            // Post Actions (Like, Comment, Share, Views, Detail Button, Save in same row)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
              child: PostActions(
                post: widget.post,
                hasReacted: widget.post.hasReacted,
                userReaction: widget.post.userReaction,
                reactionsCount: post.likesCount,
                commentsCount: post.commentsCount,
                savesCount: post.hasSaved ? 1 : 0,
                viewsCount: post.viewsCount,
                onViewsPressed: () {
                  String? currentUserId = widget.currentUserId.isNotEmpty
                      ? widget.currentUserId
                      : null;
                  if (currentUserId == null) {
                    try {
                      currentUserId =
                          Supabase.instance.client.auth.currentUser?.id;
                    } catch (_) {}
                  }
                  final isOwner =
                      currentUserId != null && currentUserId == post.userId;
                  if (isOwner) {
                    PostAnalyticsBottomSheet.show(
                      context: context,
                      postId: post.id,
                      postOwnerId: post.userId,
                      currentUserId: currentUserId,
                      post: post,
                    );
                  } else {
                    PublicPostTelemetryBottomSheet.show(
                      context: context,
                      postId: post.id,
                    );
                  }
                },
                onSourceDetailTap: (post.isShared && post.sourceId != null)
                    ? () => PostSourceHelper.navigateToSourceDetail(
                        context,
                        widget.post.post.postType.name,
                        widget.post.post.sourceId!,
                      )
                    : null,
                onCalendarTap: () {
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
                onGalleryTap: () {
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
                postType: post.isShared ? post.postType.name : null,
                onCommentPressed:
                    widget.onCommentPressed ?? _navigateToComments,
                onReactionLongPress: (offset, size) {
                  _showReactionPicker(context, offset, size, post.id);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
