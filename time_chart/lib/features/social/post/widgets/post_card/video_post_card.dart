// ============================================================
// FILE: lib/features/social/post/widgets/post_card/video_post_card.dart
// PURPOSE: Sleek, High-Definition Video Post Card
// DESIGN:
//   - Clean, cinematic video stage without cluttering dual bars
//   - ONE unified, floating Nova Intel Call-To-Action button
//   - Instagram / YouTube Premium clean visual aesthetic
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../../media_utility/media_display.dart';
import '../../models/post_model.dart';
import '../base_post_card.dart';
import '../helper/nova_media_summary_sheet.dart';
import '../helper/post_caption.dart';
import '../helper/original_owner_watermark.dart';

class VideoPostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;

  const VideoPostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
  });

  @override
  State<VideoPostCard> createState() => _VideoPostCardState();
}

class _VideoPostCardState extends State<VideoPostCard> {
  bool _isExpanded = false;

  void _openNovaMediaIntel(String primaryUrl) {
    HapticFeedback.mediumImpact();
    NovaMediaSummarySheet.show(
      context,
      mediaTitle: widget.post.post.caption ?? 'Video Session',
      authorName:
          widget.post.post.displayName ??
          widget.post.post.username ??
          'Creator',
      caption: widget.post.post.caption,
      mediaUrl: primaryUrl,
      isPodcast: false,
    );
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

    final primaryUrl = mediaFiles.isNotEmpty ? mediaFiles.first.url : '';
    final isVideo =
        widget.post.post.postType == PostType.video ||
        mediaFiles.any((m) => m.type == MediaFileType.video);

    return BasePostCard(
      post: widget.post,
      currentUserId: widget.currentUserId,
      onTap: widget.onTap,
      onCommentPressed: widget.onCommentPressed,
      onMenuPressed: widget.onMenuPressed,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Post text caption
          if (widget.post.post.caption?.isNotEmpty == true)
            PostCaption(
              text: widget.post.post.caption!,
              hashtags: widget.post.post.hashtags,
              mentions: widget.post.post.mentionedUsernames,
              isExpanded: _isExpanded,
              onExpandToggle: () => setState(() => _isExpanded = !_isExpanded),
              maxLines: widget.isInDetailView ? null : 2,
            ),

          // Main Cinematic Video Stage with SINGLE floating Nova Intel action button
          if (mediaFiles.isNotEmpty)
            Stack(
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
                      maxHeight: 480,
                    ),
                  ),
                ),

                // Single Elegant Nova Intel Action Badge (Floating Top Right)
                if (isVideo || primaryUrl.isNotEmpty)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: GestureDetector(
                      onTap: () => _openNovaMediaIntel(primaryUrl),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF00F2FE).withValues(alpha: 0.95),
                              const Color(0xFF8B5CF6).withValues(alpha: 0.95),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_awesome,
                              size: 13,
                              color: Colors.black,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Nova Intel',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.3,
                                color: Colors.black,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Video Indicator Badge (Floating Top Left)
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24, width: 0.8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.videocam_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Video',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Real Owner Watermark for Reposts
                OriginalOwnerWatermark.fromFeedPost(post: widget.post),
              ],
            ),
        ],
      ),
    );
  }
}
