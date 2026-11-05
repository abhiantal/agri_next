import 'package:flutter/material.dart';
import '../models/post_model.dart';
import 'post_card/text_post_card.dart';
import 'post_card/media_post_card.dart';
import 'post_card/poll_post_card.dart';
import 'post_card/advertisement_post_card.dart';

class PostCard extends StatelessWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;
  final VoidCallback? onNextReel;
  final VoidCallback? onPreviousReel;

  const PostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
    this.onNextReel,
    this.onPreviousReel,
  });

  @override
  Widget build(BuildContext context) {
    FeedPost resolvedPost = post;
    PostType postType = resolvedPost.post.postType;

    switch (postType) {
      case PostType.day_task:
      case PostType.weekly_task:
      case PostType.long_goal:
      case PostType.bucket_model:
      case PostType.diary_entry:
      case PostType.image:
      case PostType.video:
      case PostType.audio:
        return MediaPostCard(
          post: resolvedPost,
          currentUserId: currentUserId,
          isInDetailView: isInDetailView,
          onTap: onTap,
          onCommentPressed: onCommentPressed,
          onMenuPressed: onMenuPressed,
        );
      case PostType.poll:
        return PollPostCard(
          post: resolvedPost,
          currentUserId: currentUserId,
          isInDetailView: isInDetailView,
          onTap: onTap,
          onCommentPressed: onCommentPressed,
          onMenuPressed: onMenuPressed,
        );
      case PostType.advertisement:
        return AdvertisementPostCard(
          post: resolvedPost,
          currentUserId: currentUserId,
          isInDetailView: isInDetailView,
          onTap: onTap,
          onCommentPressed: onCommentPressed,
          onMenuPressed: onMenuPressed,
        );
      case PostType.article:
      case PostType.text:
        return TextPostCard(
          post: resolvedPost,
          currentUserId: currentUserId,
          isInDetailView: isInDetailView,
          onTap: onTap,
          onCommentPressed: onCommentPressed,
          onMenuPressed: onMenuPressed,
        );
    }
  }
}
