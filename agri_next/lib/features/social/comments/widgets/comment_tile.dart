import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:agri_next/features/social/comments/models/comments_model.dart';
import 'package:agri_next/features/social/comments/providers/comment_provider.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart' hide AppSnackbar, FuturisticLoadingIndicator, FuturisticLinearLoadingIndicator, ResponsiveContext, logE, logI, logW, logD;
import 'package:agri_next/core/services/media_service_extensions.dart';

class CommentTile extends StatefulWidget {
  final CommentModel comment;
  final String currentUserId;
  final bool isPostAuthor;
  final String? postId;
  final bool isReply;
  final bool isPinned;
  final bool isLast;
  final int index;

  const CommentTile({
    super.key,
    required this.comment,
    required this.currentUserId,
    required this.isPostAuthor,
    this.postId,
    this.isReply = false,
    this.isPinned = false,
    this.isLast = false,
    this.index = 0,
  });

  @override
  State<CommentTile> createState() => _CommentTileState();
}

class _CommentTileState extends State<CommentTile>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  String? _validAvatarUrl;
  List<String> _resolvedMediaUrls = [];
  final UniversalMediaService _mediaService = UniversalMediaService();

  late final AnimationController _likeBounceController;

  @override
  void initState() {
    super.initState();
    _likeBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      lowerBound: 0.0,
      upperBound: 0.25,
    );
    _loadAvatar();
    _resolveMedia();
  }

  @override
  void dispose() {
    _likeBounceController.dispose();
    super.dispose();
  }

  void _pulseLike() {
    _likeBounceController.forward(from: 0).then((_) {
      if (mounted) _likeBounceController.reverse();
    });
  }

  Future<void> _resolveMedia() async {
    if (widget.comment.hasMedia) {
      final items = widget.comment.media!.allItems;
      final results = await Future.wait(
        items.where((item) => item.url.isNotEmpty).map((item) async {
          return await _mediaService.getValidSignedUrl(item.url);
        }),
      );
      final List<String> resolvedList = results.whereType<String>().toList();
      if (mounted) {
        setState(() {
          _resolvedMediaUrls = resolvedList;
        });
      }
    }
  }

  Future<void> _loadAvatar() async {
    if (widget.comment.profileUrl != null) {
      final validUrl = await _mediaService.getValidAvatarUrl(
        widget.comment.profileUrl,
      );
      if (mounted) {
        setState(() {
          _validAvatarUrl = validUrl;
        });
      }
    }
  }

  String get effectivePostId =>
      (widget.postId != null && widget.postId!.isNotEmpty)
          ? widget.postId!
          : widget.comment.postId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOwnComment = widget.comment.userId == widget.currentUserId;
    final canModerate = isOwnComment || widget.isPostAuthor;

    return Padding(
      padding: EdgeInsets.only(
        left: widget.isReply ? 0 : 16,
        right: 16,
        top: 6,
        bottom: widget.isLast ? 6 : 2,
      ),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: widget.isReply ? 4 : 0,
          vertical: 4,
        ),
        decoration: const BoxDecoration(
          color: Colors.transparent,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _navigateToProfile(),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: widget.comment.isByAuthor
                      ? Border.all(color: theme.colorScheme.primary, width: 2)
                      : null,
                ),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: ClipOval(
                    child: _validAvatarUrl != null
                        ? EnhancedMediaDisplay(
                            mediaFiles: [
                              EnhancedMediaFile.fromUrl(
                                id: 'avatar',
                                url: _validAvatarUrl!,
                              ),
                            ],
                            config: const MediaDisplayConfig(
                              layoutMode: MediaLayoutMode.single,
                              mediaBucket: AppMediaBuckets.userAvatars,
                              showDate: false,
                              showFileName: false,
                              showFileSize: false,
                              allowDelete: false,
                              allowFullScreen: false,
                              enableAnimations: false,
                              borderRadius: 0,
                              transparentBackground: true,
                              maxHeight: 36,
                            ),
                          )
                        : _buildAvatarInitial(theme),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Comment Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Name, badge, timestamp
                  _buildHeader(context, theme, isOwnComment),

                  // Reply context (when replying to someone)
                  if (widget.comment.replyContextText != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        widget.comment.replyContextText!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                  // Comment text with deleted/hidden handling
                  _buildContent(context, theme),

                  // Media (image/gif/sticker)
                  if (widget.comment.hasMedia) _buildMedia(context, theme),

                  const SizedBox(height: 6),

                  // Action row
                  _buildActionRow(context, theme, canModerate, isOwnComment),
                ],
              ),
            ),

            // 3-dot menu for moderation
            if (canModerate)
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                padding: EdgeInsets.zero,
                onSelected: (value) => _handleMenuAction(context, value),
                itemBuilder: (context) => [
                  if (isOwnComment)
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit, size: 18),
                          SizedBox(width: 8),
                          Text('Edit'),
                        ],
                      ),
                    ),
                  if (canModerate)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Colors.red,
                          ),
                          SizedBox(width: 8),
                          Text('Delete', style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                  if (widget.isPostAuthor && !isOwnComment) ...[
                    const PopupMenuDivider(),
                    if (!widget.comment.isPinned)
                      const PopupMenuItem(
                        value: 'pin',
                        child: Row(
                          children: [
                            Icon(Icons.push_pin, size: 18),
                            SizedBox(width: 8),
                            Text('Pin comment'),
                          ],
                        ),
                      ),
                    if (widget.comment.isPinned)
                      const PopupMenuItem(
                        value: 'unpin',
                        child: Row(
                          children: [
                            Icon(Icons.push_pin_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Unpin comment'),
                          ],
                        ),
                      ),
                    if (!widget.comment.isHidden)
                      const PopupMenuItem(
                        value: 'hide',
                        child: Row(
                          children: [
                            Icon(Icons.visibility_off, size: 18),
                            SizedBox(width: 8),
                            Text('Hide comment'),
                          ],
                        ),
                      ),
                    if (widget.comment.isHidden)
                      const PopupMenuItem(
                        value: 'unhide',
                        child: Row(
                          children: [
                            Icon(Icons.visibility, size: 18),
                            SizedBox(width: 8),
                            Text('Unhide comment'),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarInitial(ThemeData theme) {
    final nameToUse = widget.comment.displayName?.isNotEmpty == true
        ? widget.comment.displayName!
        : widget.comment.username;
    return Center(
      child: Text(
        nameToUse?.isNotEmpty == true ? nameToUse![0].toUpperCase() : '?',
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.onPrimaryContainer,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ThemeData theme,
    bool isOwnComment,
  ) {
    final String displayName = widget.comment.displayName?.isNotEmpty == true
        ? widget.comment.displayName!
        : (widget.comment.username ?? 'Unknown');
    final String handle =
        '@${widget.comment.username ?? displayName.toLowerCase().replaceAll(' ', '')}';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Username / Handle
        Flexible(
          child: GestureDetector(
            onTap: _navigateToProfile,
            child: Text(
              handle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: widget.comment.isByAuthor
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),

        // Author badge
        if (widget.comment.isByAuthor) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              'Author',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9,
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],

        // Pinned badge
        if (widget.comment.isPinned) ...[
          const SizedBox(width: 6),
          Icon(Icons.push_pin, size: 12, color: theme.colorScheme.primary),
        ],

        const SizedBox(width: 6),

        // Timestamp
        Text(
          widget.comment.timeAgo,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            fontSize: 11,
          ),
        ),

        // Edited indicator
        if (widget.comment.isEdited) ...[
          const SizedBox(width: 4),
          Text(
            '(edited)',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              fontSize: 11,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildContent(BuildContext context, ThemeData theme) {
    if (!widget.comment.isVisible) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.5,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          widget.comment.displayContent,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }

    // Parse mentions and hashtags
    final text = widget.comment.content;
    final hasMore = text.length > 300 && !_isExpanded;
    final displayText = hasMore ? '${text.substring(0, 300)}...' : text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(children: _parseContent(displayText, theme)),
          style: theme.textTheme.bodyMedium,
        ),
        if (hasMore)
          GestureDetector(
            onTap: () => setState(() => _isExpanded = true),
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'See more',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  List<TextSpan> _parseContent(String text, ThemeData theme) {
    final List<TextSpan> spans = [];
    final mentionRegex = RegExp(r'@(\w+)');
    final hashtagRegex = RegExp(r'#(\w+)');

    int currentIndex = 0;

    // Simple parser - for production use a more robust solution
    final matches = [
      ...mentionRegex.allMatches(text),
      ...hashtagRegex.allMatches(text),
    ]..sort((a, b) => a.start.compareTo(b.start));

    for (final match in matches) {
      // Add text before match
      if (match.start > currentIndex) {
        spans.add(TextSpan(text: text.substring(currentIndex, match.start)));
      }

      // Add mention/hashtag as special span
      final isMention = match.group(0)!.startsWith('@');
      spans.add(
        TextSpan(
          text: match.group(0),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isMention
                ? theme.colorScheme.primary
                : theme.colorScheme.secondary,
            fontWeight: FontWeight.w600,
          ),
          recognizer: null, // Add TapGestureRecognizer if needed
        ),
      );

      currentIndex = match.end;
    }

    // Add remaining text
    if (currentIndex < text.length) {
      spans.add(TextSpan(text: text.substring(currentIndex)));
    }

    return spans;
  }

  Widget _buildMedia(BuildContext context, ThemeData theme) {
    if (widget.comment.media == null) return const SizedBox.shrink();

    final hasMultiple = _resolvedMediaUrls.length > 1;

    return GestureDetector(
      onTap: () {
        // Open full-screen media viewer
      },
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        width: hasMultiple ? 260 : 200,
        height: hasMultiple ? 160 : 200,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.dividerColor.withValues(alpha: 0.5)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: _resolvedMediaUrls.isNotEmpty
              ? EnhancedMediaDisplay(
                  mediaFiles: _resolvedMediaUrls.asMap().entries.map((e) {
                    return EnhancedMediaFile.fromUrl(
                      id: 'media_${e.key}',
                      url: e.value,
                    );
                  }).toList(),
                  config: MediaDisplayConfig(
                    layoutMode: hasMultiple
                        ? MediaLayoutMode.carousel
                        : MediaLayoutMode.single,
                    mediaBucket: AppMediaBuckets.bucketMedia,
                    showDate: false,
                    showFileName: false,
                    showFileSize: false,
                    allowDelete: false,
                    allowFullScreen: true,
                    enableAnimations: false,
                    borderRadius: 0,
                    maxHeight: hasMultiple ? 160 : 200,
                  ),
                )
              : _buildMediaShimmer(theme),
        ),
      ),
    );
  }

  Widget _buildMediaShimmer(ThemeData theme) {
    return Container(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      child: const Center(child: FuturisticLoadingIndicator(strokeWidth: 2)),
    );
  }

  Widget _buildActionRow(
    BuildContext context,
    ThemeData theme,
    bool canModerate,
    bool isOwnComment,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              // Like / React Button
              Material(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.1,
                ),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    _pulseLike();
                    context.read<CommentProvider>().likeComment(
                      postId: effectivePostId,
                      commentId: widget.comment.id,
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedBuilder(
                          animation: _likeBounceController,
                          builder: (context, child) {
                            final scale = 1 + _likeBounceController.value;
                            return Transform.scale(scale: scale, child: child);
                          },
                          child: widget.comment.isLikedByMe
                              ? Icon(
                                  Icons.thumb_up,
                                  size: 16,
                                  color: theme.colorScheme.primary,
                                )
                              : Icon(
                                  Icons.thumb_up_alt_outlined,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                        ),
                        const SizedBox(width: 6),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Text(
                            widget.comment.likesCount > 0
                                ? '${widget.comment.likesCount}'
                                : 'Like',
                            key: ValueKey(widget.comment.likesCount),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: widget.comment.isLikedByMe
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: widget.comment.isLikedByMe
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Dislike Button
              Material(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.1,
                ),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    context.read<CommentProvider>().dislikeComment(
                      postId: effectivePostId,
                      commentId: widget.comment.id,
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 4,
                      horizontal: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          widget.comment.isDislikedByMe
                              ? Icons.thumb_down_alt
                              : Icons.thumb_down_alt_outlined,
                          size: 16,
                          color: widget.comment.isDislikedByMe
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          widget.comment.dislikesCount > 0
                              ? '${widget.comment.dislikesCount}'
                              : 'Dislike',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: widget.comment.isDislikedByMe
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: widget.comment.isDislikedByMe
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Reply button
              if (widget.comment.canReply)
                Material(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.1,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      context.read<CommentProvider>().startReply(
                        effectivePostId,
                        widget.comment,
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Reply',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Replies count
        if (widget.comment.hasReplies) ...[
          const SizedBox(height: 8),
          Material(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                context.read<CommentProvider>().toggleReplies(
                  postId: effectivePostId,
                  commentId: widget.comment.id,
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Text(
                  widget.comment.isExpanded
                      ? widget.comment.hideRepliesText
                      : widget.comment.viewRepliesText,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _navigateToProfile() {
    context.pushNamed(
      'otherUserProfileScreen',
      pathParameters: {'userId': widget.comment.userId},
    );
  }

  Future<void> _handleMenuAction(BuildContext context, String action) async {
    HapticFeedback.selectionClick();
    final provider = context.read<CommentProvider>();

    switch (action) {
      case 'edit':
        provider.startEditing(
          widget.comment.postId,
          widget.comment,
        );
        break;

      case 'delete':
        final confirmed = await _showDeleteConfirmation(context);
        if (confirmed) {
          await provider.deleteComment(
            commentId: widget.comment.id,
            postId: widget.comment.postId,
          );
        }
        break;

      case 'pin':
        await provider.togglePinComment(
          commentId: widget.comment.id,
          postId: widget.comment.postId,
        );
        break;

      case 'unpin':
        await provider.togglePinComment(
          commentId: widget.comment.id,
          postId: widget.comment.postId,
        );
        break;

      case 'hide':
        await provider.toggleHideComment(
          commentId: widget.comment.id,
          postId: widget.comment.postId,
          hide: true,
        );
        break;

      case 'unhide':
        await provider.toggleHideComment(
          commentId: widget.comment.id,
          postId: widget.comment.postId,
          hide: false,
        );
        break;
    }
  }

  Future<bool> _showDeleteConfirmation(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete Comment'),
            content: const Text(
              'Are you sure you want to delete this comment?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }
}
