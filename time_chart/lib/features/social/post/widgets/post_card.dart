// ============================================================
// FILE: lib/features/social/post/widgets/post_card.dart
// PURPOSE: Multi-Format Dynamic Post Card Dispatcher
// ARCHITECTURE:
//   - CompositePostCard: Seamless multi-content rendering (Article + Audio + Media + Poll)
//   - ImagePostCard: Pure Instagram photo/carousel with double-tap heart
//   - VideoPostCard: 4K Video Player with single floating Nova Intel CTA
//   - AudioPodcastCard: Working AudioPlayer with interactive soundwave
//   - TaskGoalPostCard: Milestone, vision, and proof-of-work task card
//   - PollPostCard: Interactive voting engine
//   - AdvertisementPostCard: Sponsored campaign hub
//   - TextPostCard: Clean editorial micro-blogging
// ============================================================

import 'package:flutter/material.dart';
import '../models/post_model.dart';
import 'post_card/text_post_card.dart';
import 'post_card/video_post_card.dart';
import 'post_card/image_post_card.dart';
import 'post_card/audio_podcast_card.dart';
import 'post_card/task_goal_post_card.dart';
import 'post_card/poll_post_card.dart';
import 'post_card/advertisement_post_card.dart';
import 'post_card/composite_post_card.dart';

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
    final FeedPost resolvedPost = post;
    final PostType postType = resolvedPost.post.postType;

    // 1. Task & Goal Posts (Milestone, vision, proof-of-work layout)
    if (postType == PostType.day_task ||
        postType == PostType.weekly_task ||
        postType == PostType.long_goal ||
        postType == PostType.bucket_model ||
        postType == PostType.diary_entry) {
      return TaskGoalPostCard(
        post: resolvedPost,
        currentUserId: currentUserId,
        isInDetailView: isInDetailView,
        onTap: onTap,
        onCommentPressed: onCommentPressed,
        onMenuPressed: onMenuPressed,
      );
    }

    // 2. Inspect all attached content types
    final mediaItems = resolvedPost.post.media.items;
    final hasAudio = mediaItems.any((m) => m.isAudio);
    final hasVisualMedia = mediaItems.any((m) => !m.isAudio);
    final hasArticle =
        resolvedPost.post.articleData != null &&
        resolvedPost.post.articleData!.content.trim().isNotEmpty;
    final hasPoll = resolvedPost.post.pollData != null;
    final hasAd = resolvedPost.post.adData != null;

    int activeModules = 0;
    if (hasVisualMedia) activeModules++;
    if (hasAudio) activeModules++;
    if (hasArticle) activeModules++;
    if (hasPoll) activeModules++;

    // 3. Multi-Content / Hybrid Post:
    // If the post contains more than 1 module (e.g. Article + Poll, Audio + Photo,
    // Article + Audio + Images + Poll), render CompositePostCard so nothing is dropped!
    if (activeModules > 1) {
      return CompositePostCard(
        post: resolvedPost,
        currentUserId: currentUserId,
        isInDetailView: isInDetailView,
        onTap: onTap,
        onCommentPressed: onCommentPressed,
        onMenuPressed: onMenuPressed,
      );
    }

    // 4. Pure Single-Module Posts
    if (hasPoll) {
      return PollPostCard(
        post: resolvedPost,
        currentUserId: currentUserId,
        isInDetailView: isInDetailView,
        onTap: onTap,
        onCommentPressed: onCommentPressed,
        onMenuPressed: onMenuPressed,
      );
    }

    if (hasAudio) {
      return AudioPodcastCard(
        post: resolvedPost,
        currentUserId: currentUserId,
        isInDetailView: isInDetailView,
        onTap: onTap,
        onCommentPressed: onCommentPressed,
        onMenuPressed: onMenuPressed,
      );
    }

    if (hasArticle) {
      return TextPostCard(
        post: resolvedPost,
        currentUserId: currentUserId,
        isInDetailView: isInDetailView,
        onTap: onTap,
        onCommentPressed: onCommentPressed,
        onMenuPressed: onMenuPressed,
      );
    }

    if (postType == PostType.advertisement && hasAd) {
      return AdvertisementPostCard(
        post: resolvedPost,
        currentUserId: currentUserId,
        isInDetailView: isInDetailView,
        onTap: onTap,
        onCommentPressed: onCommentPressed,
        onMenuPressed: onMenuPressed,
      );
    }

    if (hasVisualMedia) {
      final isAllVideo = mediaItems.every((m) => m.isVideo);
      if (isAllVideo &&
          (postType == PostType.video || postType == PostType.reel)) {
        return VideoPostCard(
          post: resolvedPost,
          currentUserId: currentUserId,
          isInDetailView: isInDetailView,
          onTap: onTap,
          onCommentPressed: onCommentPressed,
          onMenuPressed: onMenuPressed,
        );
      }
      return ImagePostCard(
        post: resolvedPost,
        currentUserId: currentUserId,
        isInDetailView: isInDetailView,
        onTap: onTap,
        onCommentPressed: onCommentPressed,
        onMenuPressed: onMenuPressed,
      );
    }

    // Default text fallback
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
