// ============================================================
// FILE: lib/features/social/post/widgets/helper/original_owner_watermark.dart
// PURPOSE: Ultra-Premium Futuristic Glassmorphic Watermark of Real Owner for Reposts
// MODULE: Social Feed, Reels & User Profile
// ============================================================

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';

class OriginalOwnerWatermark extends StatelessWidget {
  final PostModel post;
  final bool isFloating;
  final bool isCompact;
  final VoidCallback? onTap;

  const OriginalOwnerWatermark({
    super.key,
    required this.post,
    this.isFloating = true,
    this.isCompact = false,
    this.onTap,
  });

  /// Factory helper that accepts FeedPost
  factory OriginalOwnerWatermark.fromFeedPost({
    Key? key,
    required FeedPost post,
    bool isFloating = true,
    bool isCompact = false,
    VoidCallback? onTap,
  }) {
    return OriginalOwnerWatermark(
      key: key,
      post: post.post,
      isFloating: isFloating,
      isCompact: isCompact,
      onTap: onTap,
    );
  }

  void _handleTap(BuildContext context) {
    HapticFeedback.lightImpact();
    if (onTap != null) {
      onTap!();
      return;
    }
    final targetUserId = post.originalAuthorUserId ?? post.userId;
    if (targetUserId.isNotEmpty) {
      context.pushNamed(
        'otherUserProfileScreen',
        pathParameters: {'userId': targetUserId},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only display watermark if this post is a confirmed repost or remix
    final bool isRemix = post.sourceType == 'remix';
    final bool isRepost =
        post.isRepost ||
        (post.repostedByUsername != null &&
            post.repostedByUsername!.isNotEmpty) ||
        (post.repostQuote != null && post.repostQuote!.isNotEmpty) ||
        post.sourceType == 'repost' ||
        isRemix;

    if (!isRepost) return const SizedBox.shrink();

    // If it's a remix, repostedByUsername stores original creator's identifier
    final ownerName = isRemix
        ? (post.repostedByUsername ?? 'Original Creator')
        : (post.originalAuthorDisplayName?.isNotEmpty == true
              ? post.originalAuthorDisplayName!
              : (post.displayName?.isNotEmpty == true
                    ? post.displayName!
                    : (post.originalAuthorUsername ??
                          post.username ??
                          'Original Creator')));
    final ownerUsername = isRemix
        ? (post.repostedByUsername ?? '')
        : (post.originalAuthorUsername ?? post.username ?? '');
    final ownerAvatar = post.originalAuthorProfileUrl ?? post.profileUrl;

    Widget content = InkWell(
      onTap: () => _handleTap(context),
      borderRadius: BorderRadius.circular(20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 8 : 10,
              vertical: isCompact ? 4 : 5,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF0F172A).withValues(alpha: 0.82),
                  const Color(0xFF1E293B).withValues(alpha: 0.72),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.4),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF10B981).withValues(alpha: 0.18),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Glowing Repost Glyph
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF10B981), Color(0xFF06B6D4)],
                    ),
                  ),
                  child: const Icon(
                    Icons.repeat_rounded,
                    size: 11,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 6),

                // Real Owner Mini Avatar
                UserAvatarCached(
                  imageUrl: ownerAvatar,
                  name: ownerName,
                  size: isCompact ? 18 : 22,
                ),
                const SizedBox(width: 6),

                // Real Owner Text Info
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isCompact)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isRemix ? 'REMIXED FROM' : 'ORIGINAL',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.95),
                            ),
                          ),
                          const SizedBox(width: 3),
                          if (post.isVerified)
                            const Icon(
                              Icons.verified_rounded,
                              size: 10,
                              color: Color(0xFF38BDF8),
                            ),
                        ],
                      ),
                    Text(
                      ownerUsername.isNotEmpty ? '@$ownerUsername' : ownerName,
                      style: TextStyle(
                        fontSize: isCompact ? 10.5 : 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.95),
                        letterSpacing: 0.2,
                        shadows: const [
                          Shadow(color: Colors.black87, blurRadius: 4),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 9,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (isFloating) {
      return Positioned(bottom: 12, right: 12, child: content);
    }

    return content;
  }
}
