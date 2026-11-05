import 'package:flutter/material.dart';
import '../../models/post_model.dart';
import '../base_post_card.dart';
import '../helper/post_caption.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart' hide AppSnackbar, FuturisticLoadingIndicator, ResponsiveContext, logE, logI, logW, logD;


class TextPostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;

  const TextPostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
  });

  @override
  State<TextPostCard> createState() => _TextPostCardState();
}

class _TextPostCardState extends State<TextPostCard> {
  bool _isExpanded = false;
  bool _isArticleExpanded = false;
  final PageController _pageController = PageController();
  int _currentCarouselIndex = 0;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isArticle = widget.post.post.articleData != null;
    final articleData = widget.post.post.articleData;

    Widget contentWidget = const SizedBox.shrink();
    if (widget.post.post.caption?.isNotEmpty == true) {
      contentWidget = PostCaption(
        text: widget.post.post.caption!,
        hashtags: widget.post.post.hashtags,
        mentions: widget.post.post.mentionedUsernames,
        isExpanded: _isExpanded,
        onExpandToggle: () => setState(() => _isExpanded = !_isExpanded),
        maxLines: widget.isInDetailView ? null : 2,
      );
    }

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
          contentWidget,
          if ((isArticle && articleData?.content != null) ||
              mediaList.isNotEmpty)
            _buildMixedCarousel(
              context,
              isArticle,
              articleData,
              mediaFiles,
              theme,
            ),
        ],
      ),
    );
  }

  Widget _buildMixedCarousel(
    BuildContext context,
    bool isArticle,
    ArticleData? articleData,
    List<EnhancedMediaFile> mediaFiles,
    ThemeData theme,
  ) {
    final hasArticle = isArticle && articleData?.content != null;
    final totalItems = (hasArticle ? 1 : 0) + mediaFiles.length;

    if (totalItems == 0) return const SizedBox.shrink();

    // If only one item and it's an article
    if (totalItems == 1 && hasArticle) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: _buildArticleCard(articleData, theme),
      );
    }

    // If only media (no article)
    if (!hasArticle) {
      return Container(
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
            maxHeight: 380,
          ),
        ),
      );
    }

    // Mixed Carousel (Article + Media)
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 380,
          child: PageView.builder(
            controller: _pageController,
            itemCount: totalItems,
            onPageChanged: (index) {
              setState(() => _currentCarouselIndex = index);
            },
            itemBuilder: (context, index) {
              if (index == 0 && hasArticle) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12.0,
                    vertical: 4.0,
                  ),
                  child: _buildArticleCard(articleData, theme),
                );
              }

              final mediaIndex = hasArticle ? index - 1 : index;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: EnhancedMediaDisplay(
                  mediaFiles: [mediaFiles[mediaIndex]],
                  config: MediaDisplayConfig(
                    layoutMode: MediaLayoutMode.single,
                    mediaBucket: widget.post.post.mediaBucket,
                    allowFullScreen: true,
                    allowDelete: false,
                    showDate: false,
                    maxHeight: 380,
                  ),
                ),
              );
            },
          ),
        ),
        if (totalItems > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8.0, bottom: 4.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(totalItems, (index) {
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2.0),
                  width: _currentCarouselIndex == index ? 6.0 : 4.0,
                  height: _currentCarouselIndex == index ? 6.0 : 4.0,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _currentCarouselIndex == index
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface.withValues(alpha: 0.3),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }

  Widget _buildArticleCard(ArticleData? articleData, ThemeData theme) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.article_outlined,
                      color: theme.colorScheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Article',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                PostCaption(
                  text: articleData!.content,
                  isExpanded: _isArticleExpanded,
                  onExpandToggle: () =>
                      setState(() => _isArticleExpanded = !_isArticleExpanded),
                  maxLines: widget.isInDetailView ? null : 12,
                  textStyle: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 15,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
