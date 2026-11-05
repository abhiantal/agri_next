import 'package:flutter/material.dart';


// Import your existing models, providers, and utilities
import 'package:nextgen_media_utility/nextgen_media_utility.dart' hide AppSnackbar, FuturisticLoadingIndicator, ResponsiveContext, logE, logI, logW, logD;
import '../../models/post_model.dart';
import '../base_post_card.dart';
import '../helper/post_caption.dart';

class MediaPostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;

  const MediaPostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
  });

  @override
  State<MediaPostCard> createState() => _MediaPostCardState();
}

class _MediaPostCardState extends State<MediaPostCard> {
  bool _isExpanded = false;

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
          // Post text content
          if (widget.post.post.caption?.isNotEmpty == true)
            PostCaption(
              text: widget.post.post.caption!,
              hashtags: widget.post.post.hashtags,
              mentions: widget.post.post.mentionedUsernames,
              isExpanded: _isExpanded,
              onExpandToggle: () => setState(() => _isExpanded = !_isExpanded),
              maxLines: widget.isInDetailView ? null : 2,
            ),

          // Media Section
          if (mediaList.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 4, bottom: 0),
              padding: const EdgeInsets.symmetric(horizontal: 12),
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
                  maxHeight: 380, // Reduced height as requested
                ),
              ),
            ),
        ],
      ),
    );
  }
}
