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
import 'package:url_launcher/url_launcher.dart';
import '../../models/post_model.dart';
import '../base_post_card.dart';
import '../helper/post_caption.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../media_utility/media_display.dart';
import 'audio_podcast_card.dart';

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
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  bool _isArticleExpanded = false;

  // Poll state
  String? _selectedOptionId;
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
    _selectedOptionId = _pollData?.getUserVote(widget.currentUserId);

    _pollResultController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );

    if (_showPollResults) {
      _pollResultController.value = 1.0;
    }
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
    _pollResultController.dispose();
    super.dispose();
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

  Future<void> _launchUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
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

          // 2. Editorial Article Section (if attached)
          if (hasArticle) ...[
            _buildArticleSection(articleData, theme, isDark),
            const SizedBox(height: 8),
          ],

          // 3. Visual Media Display (Photos / Videos Carousel / Single)
          if (visualMediaFiles.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(top: 2, bottom: 6),
              child: EnhancedMediaDisplay(
                mediaFiles: visualMediaFiles,
                config: MediaDisplayConfig(
                  layoutMode: visualMediaFiles.length == 1
                      ? MediaLayoutMode.single
                      : MediaLayoutMode.carousel,
                  mediaBucket: post.post.mediaBucket,
                  allowFullScreen: true,
                  allowDelete: false,
                  showDate: false,
                  borderRadius: 0,
                  maxHeight: 380,
                ),
              ),
            ),
          ],

          // 4. Working Audio Player (if attached)
          if (audioMedia.isNotEmpty) ...[
            AudioPlayerWidget(audioUrl: audioMedia.first.url, post: post),
            const SizedBox(height: 6),
          ],

          // 5. Interactive Poll Section (if attached)
          if (hasPoll) ...[
            _buildPollSection(theme, isDark),
            const SizedBox(height: 6),
          ],

          // 6. Sponsored Advertisement CTA (if attached)
          if (adData != null) ...[
            _buildAdCtaBanner(adData, theme, isDark),
            const SizedBox(height: 6),
          ],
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
                const Spacer(),
                Text(
                  '~${readingTime}m read • $wordCount words',
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurfaceVariant,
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
                onTap: (!_showPollResults && !_isPollEnded)
                    ? () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _selectedOptionId = option.id;
                        });
                      }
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
          ElevatedButton(
            onPressed: (targetUrl != null && targetUrl.isNotEmpty)
                ? () => _launchUrl(targetUrl)
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: goldColor,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ctaText,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_rounded, size: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
