import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import '../base_post_card.dart';
import '../../../../../media_utility/media_display.dart';
import '../helper/post_caption.dart';

class AdvertisementPostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;

  const AdvertisementPostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
  });

  @override
  State<AdvertisementPostCard> createState() => _AdvertisementPostCardState();
}

class _AdvertisementPostCardState extends State<AdvertisementPostCard> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final adData = widget.post.post.adData;

    final mediaFiles = widget.post.post.media.items
        .map(
          (m) => EnhancedMediaFile.fromUrl(
            id: m.id.isNotEmpty ? m.id : m.url,
            url: m.url,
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
          // Ad Header / Brand Info (Overriding default header style if needed,
          // but BasePostCard handles the standard header)

          // Caption
          if (widget.post.post.caption?.isNotEmpty == true)
            PostCaption(
              text: widget.post.post.caption!,
              hashtags: widget.post.post.hashtags,
              mentions: widget.post.post.mentionedUsernames,
              isExpanded: _isExpanded,
              onExpandToggle: () => setState(() => _isExpanded = !_isExpanded),
              maxLines: widget.isInDetailView ? null : 3,
            ),

          // Media Display
          if (mediaFiles.isNotEmpty)
            Stack(
              children: [
                EnhancedMediaDisplay(
                  mediaFiles: mediaFiles,
                  config: MediaDisplayConfig(
                    layoutMode: mediaFiles.length == 1
                        ? MediaLayoutMode.single
                        : MediaLayoutMode.carousel,
                    mediaBucket: MediaBucket.socialMedia,
                    allowFullScreen: true,
                    allowDelete: false,
                    showDate: false,
                    borderRadius: 0,
                    maxHeight: 400,
                  ),
                ),

                // Premium "Sponsored" Tag on media
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.3),
                        width: 0.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.help_outline_rounded,
                          color: Colors.white,
                          size: 10,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Sponsored',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Action Bar (CTA) over media
                if (adData != null)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: _buildAdActionBar(context, theme, adData),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildAdActionBar(
    BuildContext context,
    ThemeData theme,
    AdData adData,
  ) {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.25),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: 0.15),
                width: 1,
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  adData.advertiserName ?? 'Sponsored',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [
                      const Shadow(color: Colors.black54, blurRadius: 4),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 16),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: Colors.transparent,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: ElevatedButton(
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    context.read<PostViewProvider>().recordAdClick(
                      widget.post.post.id,
                    );
                    final rawUrl = adData.ctaUrl?.trim();
                    if (rawUrl == null || rawUrl.isEmpty) {
                      AppSnackbar.info(
                        title: 'No link provided for this promotion.',
                      );
                      return;
                    }
                    final url = Uri.tryParse(rawUrl);
                    if (url == null ||
                        !(url.scheme == 'http' || url.scheme == 'https')) {
                      AppSnackbar.error('Invalid promotion URL');
                      return;
                    }
                    try {
                      final launched = await launchUrl(
                        url,
                        mode: LaunchMode.externalApplication,
                      );
                      if (!launched && context.mounted) {
                        AppSnackbar.error('Could not open link');
                      }
                    } catch (e) {
                      logE('Failed to launch URL', error: e);
                      if (context.mounted) {
                        AppSnackbar.error('Could not open link');
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: Text(
                    adData.ctaText ?? 'Learn More',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
