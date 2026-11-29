// ============================================================
// FILE: lib/features/social/post/widgets/post_card/composite_post_card.dart
// PURPOSE: Unified Multi-Content / Hybrid Post Card
// FEATURES:
//   - Seamlessly displays ANY combination of:
//       * Caption & Mentions & Hashtags
//       * Editorial Long-Form Article
//       * Photos / Video Carousel (EnhancedMediaDisplay)
//       * Working Audio Voice Note / Podcast Player
//       * Interactive Live Poll
//       * Sponsored Campaign CTA
//   - Pure app theme styling strictly matching AppTheme & GoogleFonts.poppins
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../../models/post_model.dart';
import '../../providers/post_provider.dart';
import '../base_post_card.dart';
import '../helper/post_caption.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../media_utility/media_display.dart';
import '../../../reactions/models/reactions_model.dart';
import '../../../reactions/providers/reaction_provider.dart';
import '../../../views/providers/post_view_provider.dart';
import 'audio_podcast_card.dart';

enum _SlideType { article, media, poll }

class _CompositeSlide {
  final _SlideType type;
  final EnhancedMediaFile? mediaFile;
  const _CompositeSlide.article() : type = _SlideType.article, mediaFile = null;
  const _CompositeSlide.media(this.mediaFile) : type = _SlideType.media;
  const _CompositeSlide.poll() : type = _SlideType.poll, mediaFile = null;
}

class CompositePostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;

  const CompositePostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
  });

  @override
  State<CompositePostCard> createState() => _CompositePostCardState();
}

class _CompositePostCardState extends State<CompositePostCard>
    with TickerProviderStateMixin {
  bool _isExpanded = false;
  bool _isArticleExpanded = false;

  // Carousel state
  late PageController _pageController;
  int _currentSlideIndex = 0;

  // Double-tap heart animation for media slides
  bool _showHeartAnimation = false;
  late AnimationController _heartController;
  late Animation<double> _heartScaleAnimation;
  late Animation<double> _heartOpacityAnimation;

  // Poll state
  String? _selectedOptionId;
  bool _isVoting = false;
  late AnimationController _pollResultController;

  static const List<List<Color>> _optionGradients = [
    [AppTheme.brandPrimary, AppTheme.brandSecondary],
    [AppTheme.cyanAccent, AppTheme.blueAccent],
    [AppTheme.emeraldAccent, AppTheme.mintAccent],
    [Color(0xFFF59E0B), Color(0xFFEAB308)],
    [AppTheme.pinkAccent, AppTheme.roseAccent],
    [Color(0xFF3B82F6), Color(0xFF0EA5E9)],
  ];

  PollData? get _pollData => widget.post.post.pollData;
  bool get _hasVoted => _pollData?.hasUserVoted(widget.currentUserId) ?? false;
  bool get _isPollEnded => _pollData?.isEnded ?? false;
  bool get _showPollResults => _hasVoted || _isPollEnded;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _selectedOptionId = _pollData?.getUserVote(widget.currentUserId);

    _pollResultController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );

    if (_showPollResults) {
      _pollResultController.value = 1.0;
    }

    _heartController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _heartScaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.0,
          end: 1.25,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.25,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
    ]).animate(_heartController);

    _heartOpacityAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 1.0), weight: 40),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
    ]).animate(_heartController);

    _heartController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (mounted) setState(() => _showHeartAnimation = false);
      }
    });
  }

  @override
  void didUpdateWidget(CompositePostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasVoted =
        oldWidget.post.post.pollData?.hasUserVoted(widget.currentUserId) ??
        false;
    if (!wasVoted && _hasVoted) {
      _selectedOptionId = _pollData?.getUserVote(widget.currentUserId);
      _pollResultController.forward();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _pollResultController.dispose();
    _heartController.dispose();
    super.dispose();
  }

  Future<void> _handleDoubleTapLike() async {
    HapticFeedback.mediumImpact();
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      setState(() => _showHeartAnimation = true);
      _heartController.forward(from: 0.0);
    }

    final reactionProvider = context.read<ReactionProvider>();
    final liveState = reactionProvider.getReactionState(
      ReactionTargetType.post,
      widget.post.post.id,
    );
    final currentReaction =
        liveState.currentReaction?.name ?? widget.post.userReaction;
    if (currentReaction == null || currentReaction.isEmpty) {
      final res = await reactionProvider.togglePostLike(widget.post.post.id);
      if (mounted && res != null && res.success) {
        try {
          final updated = reactionProvider.getReactionState(
            ReactionTargetType.post,
            widget.post.post.id,
          );
          context.read<PostProvider>().syncPostReaction(
            postId: widget.post.post.id,
            userReaction: updated.currentReaction?.name,
            reactionsCount: updated.counts,
          );
        } catch (_) {}
      }
    }
  }

  List<Color> _gradient(int i) => _optionGradients[i % _optionGradients.length];

  String? _findWinnerId() {
    if (_pollData == null || _pollData!.totalVotes == 0) return null;
    PollOption? winner;
    for (final o in _pollData!.options) {
      if (winner == null || o.votes > winner.votes) winner = o;
    }
    return winner?.id;
  }

  Future<void> _launchUrl(String url, {bool isAdClick = false}) async {
    if (isAdClick) {
      context.read<PostViewProvider>().recordAdClick(widget.post.post.id);
    }
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      AppSnackbar.error('Invalid promotion URL');
      return;
    }
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        AppSnackbar.error('Could not open link');
      }
    } catch (_) {
      if (mounted) {
        AppSnackbar.error('Could not open link');
      }
    }
  }

  Future<void> _submitPollVote(String optionId) async {
    if (_showPollResults || _isPollEnded || _isVoting) return;
    HapticFeedback.selectionClick();
    final previousOption = _selectedOptionId;
    setState(() {
      _selectedOptionId = optionId;
      _isVoting = true;
    });
    final success = await context.read<PostProvider>().votePoll(
      postId: widget.post.post.id,
      optionId: optionId,
    );
    if (!mounted) return;
    setState(() {
      _isVoting = false;
      if (!success) {
        _selectedOptionId = previousOption;
      }
    });
    if (success) {
      _pollResultController.forward();
    } else {
      AppSnackbar.error('Failed to submit vote');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final post = widget.post;

    final mediaList = post.post.media.items;
    final visualMedia = mediaList.where((m) => !m.isAudio).toList();
    final audioMedia = mediaList.where((m) => m.isAudio).toList();
    final articleData = post.post.articleData;
    final hasArticle =
        articleData != null && articleData.content.trim().isNotEmpty;
    final pollData = _pollData;
    final hasPoll = pollData != null;
    final adData = post.post.adData;

    final List<EnhancedMediaFile> visualMediaFiles = visualMedia
        .map(
          (m) => EnhancedMediaFile.fromUrl(
            id: m.id.isNotEmpty ? m.id : m.url,
            url: m.url,
            fileName: m.url.split('/').last,
            thumbnailUrl: m.thumbnail,
          ),
        )
        .toList();

    // Assemble horizontal slides
    final List<_CompositeSlide> slides = [];
    if (hasArticle) {
      slides.add(const _CompositeSlide.article());
    }
    for (final file in visualMediaFiles) {
      slides.add(_CompositeSlide.media(file));
    }
    if (hasPoll) {
      slides.add(const _CompositeSlide.poll());
    }

    return BasePostCard(
      post: post,
      currentUserId: widget.currentUserId,
      onTap: widget.onTap,
      onCommentPressed: widget.onCommentPressed,
      onMenuPressed: widget.onMenuPressed,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Post Caption
          if (post.post.caption?.trim().isNotEmpty == true &&
              post.post.caption?.trim() != pollData?.question.trim())
            PostCaption(
              text: post.post.caption!,
              hashtags: post.post.hashtags,
              mentions: post.post.mentionedUsernames,
              isExpanded: _isExpanded,
              onExpandToggle: () => setState(() => _isExpanded = !_isExpanded),
              maxLines: widget.isInDetailView ? null : 3,
            ),

          // 2. Horizontal Swipeable Carousel (Multi-Content) OR Single Display
          if (slides.length > 1) ...[
            _buildUnifiedCarousel(context, slides, articleData, theme, isDark),
            const SizedBox(height: 6),
          ] else if (slides.length == 1) ...[
            if (slides[0].type == _SlideType.article)
              _buildArticleSection(articleData!, theme, isDark),
            if (slides[0].type == _SlideType.media)
              _buildSingleMedia(slides[0].mediaFile!),
            if (slides[0].type == _SlideType.poll)
              _buildPollSection(theme, isDark),
            const SizedBox(height: 6),
          ],

          // 3. Working Audio Player (if attached)
          if (audioMedia.isNotEmpty) ...[
            AudioPlayerWidget(audioUrl: audioMedia.first.url, post: post),
            const SizedBox(height: 6),
          ],

          // 4. Sponsored Advertisement CTA (if attached)
          if (adData != null) ...[
            _buildAdCtaBanner(adData, theme, isDark),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // UNIFIED HORIZONTAL CAROUSEL (PAGEVIEW RIGHT-TO-LEFT & VICE VERSA)
  // ============================================================
  Widget _buildUnifiedCarousel(
    BuildContext context,
    List<_CompositeSlide> slides,
    ArticleData? articleData,
    ThemeData theme,
    bool isDark,
  ) {
    final safeIndex = _currentSlideIndex.clamp(0, slides.length - 1);
    final carouselHeight = (MediaQuery.sizeOf(context).height * 0.50).clamp(
      340.0,
      440.0,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: carouselHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (index) {
                  setState(() => _currentSlideIndex = index);
                },
                itemBuilder: (context, index) {
                  final slide = slides[index];
                  switch (slide.type) {
                    case _SlideType.article:
                      return _buildArticleSlide(articleData!, theme, isDark);
                    case _SlideType.media:
                      return _buildMediaSlide(slide.mediaFile!, theme, isDark);
                    case _SlideType.poll:
                      return SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        child: _buildPollSection(theme, isDark),
                      );
                  }
                },
              ),

              // Top-Right Slide Counter Badge (e.g. "1 / 2")
              Positioned(
                top: 14,
                right: 18,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4.5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '${safeIndex + 1} / ${slides.length}',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),

              // Top-Left Slide Type Chip
              Positioned(
                top: 14,
                left: 18,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: slides[safeIndex].type == _SlideType.article
                        ? AppTheme.brandPrimary.withValues(alpha: 0.9)
                        : slides[safeIndex].type == _SlideType.poll
                        ? AppTheme.emeraldAccent.withValues(alpha: 0.9)
                        : Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        slides[safeIndex].type == _SlideType.article
                            ? Icons.auto_stories_rounded
                            : slides[safeIndex].type == _SlideType.poll
                            ? Icons.poll_rounded
                            : Icons.image_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        slides[safeIndex].type == _SlideType.article
                            ? 'ARTICLE'
                            : slides[safeIndex].type == _SlideType.poll
                            ? 'POLL'
                            : 'MEDIA',
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Animated Carousel Indicator Dots
        Padding(
          padding: const EdgeInsets.only(top: 8.0, bottom: 4.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(slides.length, (index) {
              final isSelected = safeIndex == index;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                width: isSelected ? 16.0 : 6.0,
                height: 6.0,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: isSelected
                      ? AppTheme.brandPrimary
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.25)
                            : Colors.black.withValues(alpha: 0.2)),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // SINGLE MEDIA SLIDE (PHOTO / VIDEO WITH DOUBLE-TAP TO LIKE)
  // ============================================================
  Widget _buildMediaSlide(
    EnhancedMediaFile file,
    ThemeData theme,
    bool isDark,
  ) {
    return _buildSingleMedia(file);
  }

  Widget _buildSingleMedia(EnhancedMediaFile file) {
    return GestureDetector(
      onDoubleTap: _handleDoubleTapLike,
      child: Stack(
        alignment: Alignment.center,
        children: [
          EnhancedMediaDisplay(
            mediaFiles: [file],
            config: MediaDisplayConfig(
              layoutMode: MediaLayoutMode.single,
              mediaBucket: widget.post.post.mediaBucket,
              allowFullScreen: true,
              allowDelete: false,
              showDate: false,
              borderRadius: 0,
              maxHeight: 440,
              transparentBackground: true,
            ),
          ),
          if (_showHeartAnimation)
            ScaleTransition(
              scale: _heartScaleAnimation,
              child: FadeTransition(
                opacity: _heartOpacityAnimation,
                child: Icon(
                  Icons.favorite_rounded,
                  size: 96,
                  color: Colors.redAccent.withValues(alpha: 0.95),
                  shadows: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 18,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // ARTICLE SLIDE (FOR HORIZONTAL CAROUSEL)
  // ============================================================
  Widget _buildArticleSlide(
    ArticleData articleData,
    ThemeData theme,
    bool isDark,
  ) {
    const indigoColor = AppTheme.brandPrimary;
    final wordCount = articleData.content.trim().split(RegExp(r'\s+')).length;
    final readingTime = (wordCount / 200).ceil();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: indigoColor.withValues(alpha: 0.3),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: indigoColor.withValues(alpha: isDark ? 0.04 : 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Article Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: indigoColor.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(15),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_stories_rounded,
                  color: indigoColor,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  'ARTICLE',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: indigoColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '~${readingTime}m read • $wordCount words',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Scrollable Article Body inside Carousel Slide
          Expanded(
            child: Scrollbar(
              thumbVisibility: false,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Text(
                  articleData.content,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    height: 1.6,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.9)
                        : Colors.black87,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ARTICLE SECTION
  // ============================================================
  Widget _buildArticleSection(
    ArticleData articleData,
    ThemeData theme,
    bool isDark,
  ) {
    const indigoColor = AppTheme.brandPrimary;
    final wordCount = articleData.content.trim().split(RegExp(r'\s+')).length;
    final readingTime = (wordCount / 200).ceil();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: indigoColor.withValues(alpha: 0.3),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Article Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: indigoColor.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(15),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_stories_rounded,
                  color: indigoColor,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  'ARTICLE',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: indigoColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '~${readingTime}m read • $wordCount words',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Article Body
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  articleData.content,
                  maxLines: _isArticleExpanded
                      ? null
                      : (widget.isInDetailView ? null : 6),
                  overflow: _isArticleExpanded || widget.isInDetailView
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    height: 1.6,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.9)
                        : Colors.black87,
                  ),
                ),
                if (!widget.isInDetailView && wordCount > 35) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _isArticleExpanded = !_isArticleExpanded);
                    },
                    child: Text(
                      _isArticleExpanded ? 'Read less' : 'Read full article...',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.brandPrimary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // INTERACTIVE POLL SECTION
  // ============================================================
  Widget _buildPollSection(ThemeData theme, bool isDark) {
    final poll = _pollData;
    if (poll == null) return const SizedBox.shrink();

    final winnerId = _findWinnerId();
    const emeraldColor = AppTheme.emeraldAccent;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: emeraldColor.withValues(alpha: 0.3),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Poll Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: emeraldColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: emeraldColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.poll_rounded,
                      size: 12,
                      color: emeraldColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'POLL',
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: emeraldColor,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '${poll.totalVotes} votes',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Poll Question
          Text(
            poll.question,
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.3,
              color: theme.colorScheme.onSurface,
            ),
          ),

          const SizedBox(height: 14),

          // Poll Options
          ...List.generate(poll.options.length, (i) {
            final option = poll.options[i];
            final grad = _gradient(i);
            final isSelected = _selectedOptionId == option.id;
            final isWinner = winnerId == option.id && _showPollResults;
            final pct = poll.getOptionPercent(option.id);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: (!_showPollResults && !_isPollEnded && !_isVoting)
                    ? () => _submitPollVote(option.id)
                    : null,
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E1E28) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? grad[0]
                          : (isDark
                                ? theme.colorScheme.outlineVariant
                                : Colors.black12),
                      width: isSelected ? 1.8 : 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Stack(
                      children: [
                        // Progress fill if results visible
                        if (_showPollResults)
                          FractionallySizedBox(
                            widthFactor: (pct / 100).clamp(0.0, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    grad[0].withValues(
                                      alpha: isSelected ? 0.35 : 0.15,
                                    ),
                                    grad[1].withValues(
                                      alpha: isSelected ? 0.25 : 0.08,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                        // Option Content
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              // Indicator / Radio
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isSelected
                                        ? grad[0]
                                        : theme.colorScheme.outline,
                                    width: isSelected ? 2 : 1.2,
                                  ),
                                  color: isSelected
                                      ? grad[0]
                                      : Colors.transparent,
                                ),
                                child: isSelected
                                    ? const Icon(
                                        Icons.check,
                                        size: 13,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  option.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              if (isWinner)
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: Icon(
                                    Icons.emoji_events_rounded,
                                    size: 16,
                                    color: Color(0xFFF59E0B),
                                  ),
                                ),
                              if (_showPollResults)
                                Text(
                                  '${pct.toStringAsFixed(0)}%',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? grad[0]
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ============================================================
  // ADVERTISEMENT CTA BANNER
  // ============================================================
  Widget _buildAdCtaBanner(AdData adData, ThemeData theme, bool isDark) {
    final ctaText = adData.ctaText?.trim().isNotEmpty == true
        ? adData.ctaText!
        : 'Learn More';
    final targetUrl = adData.ctaUrl;
    const goldColor = AppTheme.goldAccent;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: goldColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.campaign_rounded, color: goldColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  adData.advertiserName ?? 'Promoted Partner',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: goldColor,
                  ),
                ),
                if (targetUrl != null && targetUrl.isNotEmpty)
                  Text(
                    targetUrl,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: ElevatedButton(
              onPressed: (targetUrl != null && targetUrl.isNotEmpty)
                  ? () => _launchUrl(targetUrl, isAdClick: true)
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: goldColor,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      ctaText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_forward_rounded, size: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
