import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agri_next/features/social/comments/models/comments_model.dart';
import 'package:agri_next/features/social/comments/providers/comment_provider.dart';

import 'comment_tile.dart';
import 'comment_input.dart';
import 'comment_thread.dart';

class CommentSection extends StatefulWidget {
  final String postId;
  final String currentUserId;
  final bool isPostAuthor;
  final VoidCallback? onClose;
  final ScrollController? sheetController;
  final Widget? headerWidget;

  const CommentSection({
    super.key,
    required this.postId,
    required this.currentUserId,
    required this.isPostAuthor,
    this.onClose,
    this.sheetController,
    this.headerWidget,
  });

  @override
  State<CommentSection> createState() => _CommentSectionState();
}

class _CommentSectionState extends State<CommentSection>
    with SingleTickerProviderStateMixin {
  late ScrollController _scrollController;
  bool _isLoading = false;
  bool _showPinnedComment = true;
  final CommentSortBy _currentSort = CommentSortBy.threaded;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _loadComments(refresh: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadComments({bool refresh = false}) async {
    setState(() => _isLoading = true);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<CommentProvider>().loadComments(
        postId: widget.postId,
        sortBy: _currentSort,
        refresh: refresh,
      );
      if (mounted) setState(() => _isLoading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final commentProvider = Provider.of<CommentProvider>(context);
    final commentsList = commentProvider.getCommentsList(widget.postId);
    final pinnedComment = commentsList.pinnedComment;
    final comments = commentsList.comments;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      resizeToAvoidBottomInset: false,
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              controller: widget.sheetController ?? _scrollController,
              physics: const ClampingScrollPhysics(),
              slivers: [
                if (widget.sheetController != null)
                  SliverToBoxAdapter(
                    child: Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 12, bottom: 4),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.3,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                SliverAppBar(
                  title: const Text('Comments'),
                  centerTitle: true,
                  pinned: true,
                  primary: widget.sheetController == null,
                  foregroundColor: theme.colorScheme.onSurface,
                  elevation: 0,
                  automaticallyImplyLeading: widget.sheetController == null,
                ),
                if (widget.headerWidget != null)
                  SliverToBoxAdapter(child: widget.headerWidget!),
                if (pinnedComment != null && _showPinnedComment)
                  SliverToBoxAdapter(
                    child: _buildPinnedComment(context, pinnedComment),
                  ),
                if (_isLoading && comments.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildLoadingState(theme),
                  )
                else if (comments.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(context, theme),
                  )
                else
                  _buildCommentsSliverList(context, comments, pinnedComment),
              ],
            ),
          ),
          CommentInput(
            postId: widget.postId,
            currentUserId: widget.currentUserId,
            isPostAuthor: widget.isPostAuthor,
          ),
        ],
      ),
    );
  }

  Widget _buildPinnedComment(BuildContext context, CommentModel comment) {
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.push_pin, size: 14, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Pinned comment',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (widget.isPostAuthor)
                IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () {
                    context
                        .read<CommentProvider>()
                        .togglePinComment(
                          commentId: comment.id,
                          postId: widget.postId,
                        )
                        .then((_) {
                          setState(() => _showPinnedComment = false);
                        });
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
          const SizedBox(height: 8),
          CommentTile(
            comment: comment,
            currentUserId: widget.currentUserId,
            isPostAuthor: widget.isPostAuthor,
            isPinned: true,
          ),
        ],
      ),
    );
  }

  Widget _buildCommentsSliverList(
    BuildContext context,
    List<CommentModel> comments,
    CommentModel? pinnedComment,
  ) {
    final displayComments = pinnedComment != null && _showPinnedComment
        ? comments.where((c) => c.id != pinnedComment.id).toList()
        : comments;

    // Filter to only root comments for threaded view and deduplicate by ID
    final List<CommentModel> listToRender;
    final seenIds = <String>{};
    if (_currentSort == CommentSortBy.threaded) {
      listToRender = displayComments
          .where((c) => c.isRoot && seenIds.add(c.id))
          .toList();
    } else {
      listToRender = displayComments
          .where((c) => seenIds.add(c.id))
          .toList();
    }

    return SliverPadding(
      padding: const EdgeInsets.only(bottom: 16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final comment = listToRender[index];

          if (_currentSort == CommentSortBy.threaded) {
            return CommentThreadWidget(
              key: ValueKey(comment.id),
              comment: comment,
              currentUserId: widget.currentUserId,
              isPostAuthor: widget.isPostAuthor,
              postId: widget.postId,
              index: index,
            );
          }

          // Flat view - show all comments
          final bgColor = index % 2 == 0
              ? Colors.transparent
              : Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.2);

          return Container(
            color: bgColor,
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: CommentThreadWidget(
              key: ValueKey(comment.id),
              comment: comment,
              currentUserId: widget.currentUserId,
              isPostAuthor: widget.isPostAuthor,
              postId: widget.postId,
              isLast: index == listToRender.length - 1,
              index: index,
            ),
          );
        }, childCount: listToRender.length),
      ),
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FuturisticLoadingIndicator(
            strokeWidth: 2,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            'Loading comments...',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chat_bubble_outline,
                size: 64,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.5,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No comments yet',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Be the first to share your thoughts!',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
